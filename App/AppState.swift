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
import Combine

/// The single source of truth for the app.
///
/// Every hardware or persistence dependency is injected as a protocol, so the
/// state machine can be driven by fakes in tests. Concrete service types are
/// wired only in `AppCoordinator`.
@MainActor
final class AppState: ObservableObject {

    // MARK: - UI-visible state

    @Published private(set) var displays: [DisplayInfo] = []
    @Published private(set) var connectionState: ConnectionState = .reconfiguring
    @Published private(set) var detectedArrangement: DisplayArrangement = .unavailable
    @Published private(set) var preferences: DisplayPreferences
    /// The layout that `undoLastChange()` will restore, if any.
    @Published private(set) var lastSnapshot: DisplaySnapshot?
    /// The preset currently in flight, for the "Applying…" indicator.
    @Published private(set) var pendingPreset: ArrangementPreset?
    /// A transient, user-presentable failure. Rendered as text, never as color alone.
    @Published var lastError: String?
    @Published private(set) var isApplying = false
    /// Mirrors `LoginItemManaging.isEnabled` so SwiftUI can bind to it.
    @Published private(set) var launchAtLogin: Bool
    /// Brief post-change confirmation, shown only when the preference is enabled.
    @Published private(set) var confirmationMessage: String?

    // MARK: - Dependencies

    private let discovery: DisplayProviding
    private let applier: ArrangementApplying
    private let restorer: ArrangementRestoring
    private let prefs: PreferencesStoring
    private let loginItem: LoginItemManaging
    private let diagnostics: DiagnosticsProviding
    private let connectionStateResolver: ([DisplayInfo]) -> ConnectionState

    /// Set by the coordinator so shortcut changes can be re-registered.
    /// AppState is `@MainActor`, so the callback always runs on the main actor.
    var onShortcutsChanged: (@MainActor () -> Void)?

    private var confirmationTask: Task<Void, Never>?

    // MARK: - Init

    init(
        discovery: DisplayProviding,
        applier: ArrangementApplying,
        restorer: ArrangementRestoring,
        prefs: PreferencesStoring,
        loginItem: LoginItemManaging,
        diagnostics: DiagnosticsProviding,
        connectionStateResolver: @escaping ([DisplayInfo]) -> ConnectionState = { AppState.defaultConnectionState($0) }
    ) {
        self.discovery = discovery
        self.applier = applier
        self.restorer = restorer
        self.prefs = prefs
        self.loginItem = loginItem
        self.diagnostics = diagnostics
        self.connectionStateResolver = connectionStateResolver
        self.preferences = prefs.preferences
        self.launchAtLogin = loginItem.isEnabled

        // Read the hardware once so the first frame is accurate. This only
        // observes: a custom arrangement is never overwritten on launch.
        refreshDisplays(discovery.currentDisplays())
    }

    // MARK: - Derived state

    var builtInDisplay: DisplayInfo? {
        displays.first { $0.isBuiltIn }
    }

    var externalDisplay: DisplayInfo? {
        displays.first { $0.isExternal }
    }

    var primaryDisplay: DisplayInfo? {
        displays.first { $0.isPrimary }
    }

    var displayCountText: String {
        // Count active displays only: discovery can fall back to a list that
        // still includes offline displays (§9.4).
        let count = displays.filter(\.isActive).count
        return "\(count) display\(count == 1 ? "" : "s")"
    }

    var isReady: Bool {
        connectionState == .ready
    }

    var canUndo: Bool {
        lastSnapshot != nil && !isApplying
    }

    /// Orientation of the live layout, inferred from frames when the layout is custom.
    var orientation: ArrangementDetector.Orientation? {
        guard let builtIn = builtInDisplay, let external = externalDisplay,
              builtIn.isActive, external.isActive,
              !builtIn.isMirrored, !external.isMirrored else {
            return nil
        }
        return ArrangementDetector.inferOrientation(builtIn: builtIn, external: external)
    }

    var isSwapAvailable: Bool {
        guard detectedArrangement != .unavailable else { return false }
        return detectedArrangement.preset != nil || orientation != nil
    }

    /// `true` when the current layout is side by side, `nil` when unknown.
    var isHorizontalArrangement: Bool? {
        if let preset = detectedArrangement.preset { return preset.isHorizontal }
        switch orientation {
        case .horizontal: return true
        case .vertical: return false
        case nil: return nil
        }
    }

    /// Actions whose enabled shortcuts share the same key combination.
    var shortcutConflicts: [ShortcutAction] {
        var groups: [String: [ShortcutAction]] = [:]
        for action in ShortcutAction.allCases {
            guard let shortcut = preferences.shortcuts[action], shortcut.isEnabled else { continue }
            groups["\(shortcut.keyCode)-\(shortcut.modifiers)", default: []].append(action)
        }
        var conflicting = Set<ShortcutAction>()
        for actions in groups.values where actions.count > 1 {
            conflicting.formUnion(actions)
        }
        return ShortcutAction.allCases.filter { conflicting.contains($0) }
    }

    var preferencesPublisher: AnyPublisher<DisplayPreferences, Never> {
        $preferences.eraseToAnyPublisher()
    }

    // MARK: - Refreshing

    /// Re-reads the hardware. Never applies anything, so a custom arrangement survives launch.
    func refreshDisplays() async {
        refreshDisplays(discovery.currentDisplays())
    }

    /// Updates state from a list already read by the monitoring service.
    func refreshDisplays(_ current: [DisplayInfo]) {
        displays = current
        let previousState = connectionState
        connectionState = connectionStateResolver(current)
        if connectionState == .ready, previousState != .ready {
            // A display error (e.g. "no external monitor") must not linger
            // after the display reconnects and the state returns to ready.
            lastError = nil
        }
        detectedArrangement = ArrangementDetector.detect(
            builtIn: current.first { $0.isBuiltIn },
            external: current.first { $0.isExternal }
        )
    }

    // MARK: - Commands

    func toggleArrangement() async {
        guard beginTransaction() else { return }
        defer { endTransaction() }

        refreshDisplays(discovery.currentDisplays())
        if let message = connectionErrorMessage() {
            lastError = message
            return
        }
        guard let target = ArrangementPolicy.toggleTarget(
            current: detectedArrangement,
            orientation: orientation,
            prefs: preferences
        ) else {
            lastError = "There is nothing to toggle for the current arrangement."
            return
        }
        await applyTarget(target)
    }

    func swapDisplays() async {
        guard beginTransaction() else { return }
        defer { endTransaction() }

        refreshDisplays(discovery.currentDisplays())
        if let message = connectionErrorMessage() {
            lastError = message
            return
        }
        // A custom layout has no preset to reverse, so tell Swap where the
        // external display actually sits. Presets already carry that side.
        // Compare midpoints on the inferred axis: orientation tolerates up to
        // 1 pt of overlap, so strict edge tests could miss a valid side.
        var externalSide: ArrangementPolicy.ExternalSide?
        if detectedArrangement == .custom,
           let builtIn = builtInDisplay, let external = externalDisplay,
           let orientation {
            switch orientation {
            case .horizontal:
                externalSide = external.frame.midX <= builtIn.frame.midX ? .left : .right
            case .vertical:
                // Global CG coordinates grow downward: smaller y is above.
                externalSide = external.frame.midY <= builtIn.frame.midY ? .above : .below
            }
        }

        guard let target = ArrangementPolicy.swapTarget(
            current: detectedArrangement,
            orientation: orientation,
            prefs: preferences,
            externalSide: externalSide
        ) else {
            lastError = "Swap is unavailable for the current arrangement."
            return
        }
        await applyTarget(target)
    }

    func apply(preset: ArrangementPreset) async {
        guard beginTransaction() else { return }
        defer { endTransaction() }

        refreshDisplays(discovery.currentDisplays())
        if let message = connectionErrorMessage() {
            lastError = message
            return
        }
        await applyTarget(preset)
    }

    func applyHorizontal() async {
        guard beginTransaction() else { return }
        defer { endTransaction() }

        refreshDisplays(discovery.currentDisplays())
        if let message = connectionErrorMessage() {
            lastError = message
            return
        }
        await applyTarget(ArrangementPolicy.horizontalPreset(for: preferences))
    }

    func applyVertical() async {
        guard beginTransaction() else { return }
        defer { endTransaction() }

        refreshDisplays(discovery.currentDisplays())
        if let message = connectionErrorMessage() {
            lastError = message
            return
        }
        await applyTarget(ArrangementPolicy.verticalPreset(for: preferences))
    }

    func undoLastChange() async {
        guard beginTransaction() else { return }
        defer { endTransaction() }

        refreshDisplays(discovery.currentDisplays())
        guard let snapshot = lastSnapshot else {
            lastError = DisplayConfigurationError.noUndoAvailable.errorDescription
            return
        }
        guard snapshotMatchesCurrentDisplays(snapshot) else {
            lastSnapshot = nil
            lastError = DisplayConfigurationError.snapshotStale.errorDescription
            return
        }

        do {
            try await restorer.restore(snapshot: snapshot, permanent: preferences.permanentConfiguration)
            lastSnapshot = nil
            lastError = nil
            refreshDisplays(discovery.currentDisplays())
        } catch {
            present(error)
            refreshDisplays(discovery.currentDisplays())
        }
    }

    // MARK: - Transactions

    /// Returns `false` when a transaction is already running, so overlapping
    /// hotkey presses are dropped rather than queued.
    private func beginTransaction() -> Bool {
        guard !isApplying else { return false }
        isApplying = true
        lastError = nil
        // A confirmation from a previous apply must not linger into this one.
        confirmationMessage = nil
        confirmationTask?.cancel()
        return true
    }

    private func endTransaction() {
        isApplying = false
        pendingPreset = nil
    }

    private func applyTarget(_ preset: ArrangementPreset) async {
        pendingPreset = preset
        let alignment = alignment(for: preset)
        // Captured before the change, but only published as undoable once the
        // change is verified: undo always restores the last verified layout.
        let before = captureSnapshot()

        do {
            try await applier.apply(
                preset: preset,
                alignment: alignment,
                permanent: preferences.permanentConfiguration
            )
            if let before {
                lastSnapshot = before
            }
            recordLastUsed(preset)
            lastError = nil
            refreshDisplays(discovery.currentDisplays())
            announceSuccess(preset)
        } catch {
            present(error)
            refreshDisplays(discovery.currentDisplays())
        }
    }

    private func alignment(for preset: ArrangementPreset) -> AlignmentMode {
        if preset.isHorizontal {
            return preferences.horizontalAlignment.isValid(forHorizontal: true)
                ? preferences.horizontalAlignment
                : .center
        }
        return preferences.verticalAlignment.isValid(forHorizontal: false)
            ? preferences.verticalAlignment
            : .center
    }

    private func captureSnapshot() -> DisplaySnapshot? {
        let current = discovery.currentDisplays()
        guard !current.isEmpty else { return nil }
        let primaryID = current.first(where: { $0.isPrimary })?.id ?? current[0].id
        return DisplaySnapshot(displays: current, primaryID: primaryID, capturedAt: Date())
    }

    private func snapshotMatchesCurrentDisplays(_ snapshot: DisplaySnapshot) -> Bool {
        guard !displays.isEmpty else { return false }
        let liveIDs = Set(displays.map(\.id))
        let savedIDs = Set(snapshot.displays.map(\.id))
        guard liveIDs == savedIDs else { return false }
        for saved in snapshot.displays {
            guard let live = displays.first(where: { $0.id == saved.id }) else { return false }
            if live.logicalSize != saved.logicalSize { return false }
            // Validate the connected displays (identity + geometry), not
            // their origins: the snapshot deliberately records the PRE-change
            // layout, so its origins can never match the post-change live
            // layout. A user-rearranged layout is still undoable — undo means
            // "restore the arrangement that preceded our change".
        }
        return true
    }

    /// The blocking failure for the current connection state, or `nil` when
    /// commands may proceed. Returned as ready-to-present text.
    private func connectionErrorMessage() -> String? {
        switch connectionState {
        case .ready:
            return nil
        case .builtInOnly:
            return DisplayConfigurationError.builtInOnly.errorDescription
        case .externalOnly:
            return DisplayConfigurationError.externalOnly.errorDescription
        case .mirrored:
            return DisplayConfigurationError.mirrored.errorDescription
        case .unsupportedMultipleDisplays:
            return DisplayConfigurationError.unsupportedMultipleDisplays.errorDescription
        case .reconfiguring:
            return DisplayConfigurationError.reconfigurationInProgress.errorDescription
        case .error:
            // `.error` covers any read failure (including "no active displays"),
            // so it gets its own honest copy instead of the no-external-monitor
            // message, which would be misleading here (§14).
            return "Display configuration error — check that your displays are connected and try again."
        }
    }

    // MARK: - Preferences

    @discardableResult
    private func updatePreferences(_ mutate: (inout DisplayPreferences) -> Void) -> Bool {
        var updated = prefs.preferences
        mutate(&updated)
        guard updated != prefs.preferences else { return false }
        prefs.preferences = updated
        preferences = updated
        return true
    }

    func restoreDefaultPreferences() {
        guard preferences != .restoreDefaults else { return }
        prefs.preferences = .restoreDefaults
        preferences = .restoreDefaults
        shortcutsDidChange()
    }

    func setPreferredHorizontal(_ preset: ArrangementPreset) {
        guard preset.isHorizontal else { return }
        updatePreferences { $0.preferredHorizontal = preset }
    }

    func setPreferredVertical(_ preset: ArrangementPreset) {
        guard !preset.isHorizontal else { return }
        updatePreferences { $0.preferredVertical = preset }
    }

    func setHorizontalAlignment(_ mode: AlignmentMode) {
        guard mode.isValid(forHorizontal: true) else { return }
        updatePreferences { $0.horizontalAlignment = mode }
    }

    func setVerticalAlignment(_ mode: AlignmentMode) {
        guard mode.isValid(forHorizontal: false) else { return }
        updatePreferences { $0.verticalAlignment = mode }
    }

    func setRememberLastUsed(_ enabled: Bool) {
        updatePreferences { $0.rememberLastUsed = enabled }
    }

    func setPermanentConfiguration(_ permanent: Bool) {
        updatePreferences { $0.permanentConfiguration = permanent }
    }

    func setDirectClickMode(_ enabled: Bool) {
        updatePreferences { $0.directClickMode = enabled }
    }

    func setShowConfirmation(_ enabled: Bool) {
        updatePreferences { $0.showConfirmation = enabled }
    }

    func setShortcut(_ shortcut: KeyboardShortcut, for action: ShortcutAction) {
        guard updatePreferences({ $0.shortcuts[action] = shortcut }) else { return }
        shortcutsDidChange()
    }

    func setShortcutEnabled(_ enabled: Bool, for action: ShortcutAction) {
        guard var shortcut = preferences.shortcuts[action] else { return }
        shortcut.isEnabled = enabled
        setShortcut(shortcut, for: action)
    }

    /// Persists a complete shortcut map (the settings draft) and re-registers.
    func applyShortcuts(_ shortcuts: [ShortcutAction: KeyboardShortcut]) {
        guard updatePreferences({ $0.shortcuts = shortcuts }) else { return }
        shortcutsDidChange()
    }

    func resetShortcuts() {
        applyShortcuts(ShortcutAction.defaults)
    }

    func shortcutsDidChange() {
        onShortcutsChanged?()
    }

    private func recordLastUsed(_ preset: ArrangementPreset) {
        guard preferences.rememberLastUsed else { return }
        updatePreferences { prefs in
            if preset.isHorizontal {
                prefs.lastUsedHorizontal = preset
            } else {
                prefs.lastUsedVertical = preset
            }
        }
    }

    // MARK: - Login item

    func setLaunchAtLogin(_ enabled: Bool) {
        // Trust the live SMAppService status, not the cached UI value — an
        // external change in System Settings must not turn the toggle into a
        // silent no-op.
        guard enabled != loginItem.isEnabled else { return }
        do {
            try loginItem.setEnabled(enabled)
            launchAtLogin = loginItem.isEnabled
            lastError = nil
        } catch {
            launchAtLogin = loginItem.isEnabled
            if let configurationError = error as? DisplayConfigurationError {
                present(configurationError)
            } else {
                present(DisplayConfigurationError.launchAtLoginFailed(error.localizedDescription))
            }
        }
    }

    // MARK: - Diagnostics

    func copyDiagnosticReport() {
        diagnostics.copyToPasteboard()
    }

    var diagnosticReportText: String {
        diagnostics.reportText()
    }

    /// Context handed to `DiagnosticsService` so its report can describe app state.
    var diagnosticStateSummary: String {
        var lines: [String] = []
        lines.append("Connection: \(connectionState.rawValue)")
        lines.append("Detected arrangement: \(detectedArrangement.rawValue)")
        lines.append("Displays: \(displays.count)")
        lines.append("Preferred horizontal: \(preferences.preferredHorizontal.rawValue)")
        lines.append("Preferred vertical: \(preferences.preferredVertical.rawValue)")
        lines.append("Horizontal alignment: \(preferences.horizontalAlignment.rawValue)")
        lines.append("Vertical alignment: \(preferences.verticalAlignment.rawValue)")
        lines.append("Permanent configuration: \(preferences.permanentConfiguration)")
        lines.append("Remember last used: \(preferences.rememberLastUsed)")
        lines.append("Undo available: \(lastSnapshot != nil)")
        if let error = lastError {
            lines.append("Last error: \(error)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Errors and confirmation

    func present(_ error: Error) {
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            lastError = description
        } else {
            lastError = error.localizedDescription
        }
    }

    func clearError() {
        lastError = nil
    }

    private func announceSuccess(_ preset: ArrangementPreset) {
        guard preferences.showConfirmation else { return }
        confirmationMessage = confirmationText(for: preset)
        confirmationTask?.cancel()
        confirmationTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            self?.confirmationMessage = nil
        }
    }

    private func confirmationText(for preset: ArrangementPreset) -> String {
        switch preset {
        case .horizontalExternalLeft:
            return "External display moved to the left"
        case .horizontalExternalRight:
            return "External display moved to the right"
        case .verticalExternalAbove:
            return "External display moved above"
        case .verticalExternalBelow:
            return "External display moved below"
        }
    }

    // MARK: - Fallback connection-state logic

    /// Used only when no resolver is injected. `AppCoordinator` passes
    /// `DisplayDiscoveryService.connectionState(for:)`.
    nonisolated static func defaultConnectionState(_ displays: [DisplayInfo]) -> ConnectionState {
        guard !displays.isEmpty else { return .builtInOnly }
        if displays.contains(where: { $0.isMirrored }) { return .mirrored }

        let builtIn = displays.filter { $0.isBuiltIn }
        let external = displays.filter { $0.isExternal }

        if external.count > 1 || builtIn.count > 1 { return .unsupportedMultipleDisplays }
        if builtIn.count == 1 && external.count == 1 { return .ready }
        if builtIn.isEmpty && !external.isEmpty { return .externalOnly }
        return .builtInOnly
    }
}
