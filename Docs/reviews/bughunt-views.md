# DisplayShift — Views / Layout / Accessibility Bug Hunt

**Auditor:** adversarial code review (subagent), read-only on source
**Date:** 2026-11-30
**Scope:** all 11 files in `Views/`, `App/StatusItemCoordinator.swift`, `App/AppState.swift`, `Models/DisplayArrangement.swift`, `Models/DisplayPreferences.swift`, `Models/KeyboardShortcut.swift`, plus cross-checks in `Engine/DisplayLayoutEngine.swift` and `Engine/ArrangementDetector.swift`.
**Build status claimed by task:** builds, 145 tests pass. No source modified; only this file created.

## Findings

| # | Severity | Location | Failure scenario | Minimal fix |
|---|---|---|---|---|
| F-1 | High | `App/AppState.swift:217-221` | In `swapDisplays()`, for a `.custom` layout the vertical side is mapped backwards: `external.frame.minY >= builtIn.frame.maxY` (external is **below**) is recorded as `.above`, and `external.frame.maxY <= builtIn.frame.minY` (external is **above**) is recorded as `.below`. Quartz y grows downward, and `DisplayPreviewView`/`ArrangementDetector` agree on that convention. Result: Swap on a custom vertical arrangement applies the reversed preset of the *opposite* side, so Swap does not reverse the layout and can move the external display to the wrong side. | Swap the two assignments: `minY >= maxY` -> `.below`, `maxY <= minY` -> `.above`. |
| F-2 | Medium | `App/StatusItemCoordinator.swift:58,138-146` | `popover.contentSize` is computed once in `init` from `hosting.view.fittingSize`. The popover size is never recomputed when SwiftUI content grows (e.g. an `InlineErrorMessage`/confirmation appears, or a longer localized string). The fixed size can clip the new content or leave an oversized empty popover after content shrinks. | Recompute `popover.contentSize = Self.contentSize(for: hosting)` in `togglePopover()` right before `show(...)`, and keep the width clamp. |
| F-3 | Medium | `Views/DisplayPreviewView.swift:143,151` | The "compact marker" (`Mac`/`Ext`) that is supposed to keep a non-color identification channel is gated on `rect.width > 12 && rect.height > 8`. Any rectangle that is drawn (the shape floor is `max(2, ...)`) but smaller than that threshold renders with **no** text/marker at all, so the display is identified by fill color and stroke alone. This is reachable for small single-display previews and for the smaller display in very small preset cells. The threshold also does not scale the 8 pt font to the rect, so at 13x9 px the marker overflows its rectangle. | Either (a) make the marker condition match the draw floor and scale the font with the rect, or (b) drop the "all rendered sizes" claim and document the color-only fallback. Prefer (a) for the stated accessibility goal. |
| F-4 | Low | `Views/ShortcutSettingsView.swift:89-90,263-295` | The local `NSEvent` key monitor is installed in `startRecording` and removed in `stopRecording`/`onDisappear`. Switching Settings tabs (or, in some SwiftUI lifecycles, the tab content not disappearing) can leave the monitor attached, so key presses keep being swallowed while the user is on another tab; `recordingAction` also stays set. Escape is handled inside the monitor by calling `stopRecording()`, which mutates state from within the handler. | Tie recording to a view-scoped task/onChange of a recording flag, cancel on tab change, and remove the monitor in the same scope; or disable tab switching while `recordingAction != nil`. |
| F-5 | Low | `Views/ShortcutSettingsView.swift:60-62,228-236` | Internal duplicate shortcuts are reported through `DisplayConfigurationError.hotkeyConflict`, whose `errorDescription` says the shortcut "is already used by **another app**". That copy is wrong for an in-app duplicate and misleads the user. | Add a dedicated `hotkeyDuplicate` case (or a local string) with copy like "This shortcut is used by more than one action." |
| F-6 | Low | `Views/ArrangementControlsView.swift:62-66` | `swapSymbol` uses `appState.isHorizontalArrangement == false`. When orientation is unknown (`nil`, e.g. overlapping/diagonal custom layout) the comparison is `false`, so the horizontal swap glyph is chosen even though the layout may be vertical. | Use `appState.isHorizontalArrangement == true` for the horizontal glyph and default to the vertical glyph (or an orientation-neutral glyph) when `nil`. |
| F-7 | Low | `Views/DisplayInformationView.swift` (card) | The per-display card exposes `Mirrored` as a visible badge and `Position` as a grid row, but `accessibilitySummary(for:)` does not include mirrored status or position, so VoiceOver users do not hear them. | Append mirrored state and origin to `accessibilitySummary`. |
| F-8 | Nit | `Views/MenuBarView.swift:49` | The popover content animation is gated on Reduce Motion, but the About `.sheet` and the General "Restore Defaults" `confirmationDialog` are not, so those transitions still animate under Reduce Motion. | Gate those presentations with the same `accessibilityReduceMotion` check (or rely on the system, which already reduces sheet motion). |

### Binding audit (no wrong-field bindings found)

All controls trace to the correct state field and setter:

- `GeneralSettingsView`: `launchAtLogin`->`setLaunchAtLogin`; `showConfirmation`->`setShowConfirmation`; `directClickMode`->`setDirectClickMode`; `rememberLastUsed`->`setRememberLastUsed`; `sessionOnly` (inverted)->`setPermanentConfiguration(!$0)`. (`Views/GeneralSettingsView.swift:100-117`)
- `ArrangementSettingsView`: preferred H/V via `setPreferredHorizontal/Vertical`; alignments via `setHorizontalAlignment/setVerticalAlignment` with `isValid` gating; preview uses the stored (validated) value. (`Views/ArrangementSettingsView.swift:148-170`)
- `MenuBarView`: `launchAtLogin`->`setLaunchAtLogin`; Undo button->`undoLastChange`. (`Views/MenuBarView.swift:104-118,140-148`)
- `PresetGridView`: cell->`apply(preset:)`; active/preferred derived from `detectedArrangement` and `preferences.preferredHorizontal/Vertical`. (`Views/PresetGridView.swift:33-36,46-48`)
- `ShortcutSettingsView`: draft is local; `Apply`->`applyShortcuts(draft)`; `Enabled` toggle mutates `draft[action].isEnabled`; reset/restore mutate draft only. (`Views/ShortcutSettingsView.swift:178-184,238-250`)
- `StatusItemCoordinator`: direct-click reads `appState.preferences.directClickMode` on every click. (`App/StatusItemCoordinator.swift:86-95`)

No control was found that updates a published value without persisting, or persists to the wrong field. The one state-mapping defect is F-1 (not a binding defect but an inverted side classification).

## Trace 1 — Live preview geometry (`DisplayPreviewView`)

**Math.** `PreviewItem.rect = display.frame` (global Quartz coords, signed). `boundingRect(of:)` unions all rects with `CGRect.union`, which handles negative origins correctly (`Views/DisplayPreviewView.swift:219-226`). `geometry(in:)` computes:
- `availableWidth/Height = max(1, size - 16)` (8 pt inset each side) — `:172-174`
- `scale = min(availableWidth/bounds.width, availableHeight/bounds.height)` — `:175`
- `offset` centers the scaled bounding box — `:176-180`
- `rect(for:)` maps `x = offset.x + (item.rect.minX - bounds.minX) * scale` — `:160-167`

Because `item.rect.minX >= bounds.minX`, the term is non-negative, so negative global coordinates are folded into the left/top edge and the whole layout is re-anchored. Aspect ratio is preserved (single uniform scale). Empty display list returns `scale: 0` and renders nothing (`:168-171`, `:227-228`); the accessibility label becomes "No displays connected." (`:257-258`). Zero-size or non-finite bounds are rejected by the `bounds.width > 0 && bounds.height > 0` guard (`:168`), and `availableWidth/Height` use `max(1, ...)` so there is no division by zero.

**States.** `.error`/`.reconfiguring`/mirrored are not special-cased in the view; it draws whatever `displays` contains. Mirrored displays collapse to one rectangle (overlapping frames), which is visually ambiguous but not a crash. Synthetic preset previews use fixed 1470x956 / 2560x1440 sizes and primary = built-in (`:51-90`); if `DisplayLayoutEngine.origins` throws the preview is blank (acceptable fallback).

**Marker floor (F-3).** Full name shows when `rect.width > 54 && rect.height > 22`; otherwise the `Mac`/`Ext` marker shows when `rect.width > 12 && rect.height > 8` (`:143-152`). Rectangles below 12x8 get neither, so identification becomes color-only. The 8 pt font is not scaled to the rect.

**Verified correct.** Negative-origin union/offset math; uniform scale; empty-state guard; primary star gating (`rect.height > 16`); `accessibilityElement(children: .contain)` plus per-display labels.

## Trace 2 — Preset grid

`PresetGridView` is a 2x2 `LazyVGrid` (`:14-24`). Each cell is a `Button` containing `DisplayPreviewView(preset:height:40)` (`:38`). The preview fits its cell via `GeometryReader`, so rectangles do not overflow the cell (the scaled bounding box is clamped to `available` size). Labels are suppressed in the diagram (`showsLabels` defaults to `false`), so identity comes from fill/stroke color plus the compact `Mac`/`Ext` marker (F-3) and the caption below.

- Active: `appState.detectedArrangement == DisplayArrangement(preset: preset)` (`:31`). For `.custom`/`.unavailable` this is `false` for all four, so no cell is highlighted — correct, since none of the presets is in effect.
- Preferred: `preset == preferredPreset(for: preset)`, where `preferredPreset` selects `preferredHorizontal`/`preferredVertical` by `preset.isHorizontal` (`:110-113`). Exactly one horizontal and one vertical cell shows the star+`H`/`V` badge. The badge is `accessibilityHidden(true)` and the preferred state is folded into `accessibilityValue` (`:79-81`).
- `accessibilityLabel` = `preset.accessibilityDescription` for every cell (`:78`), so all four presets have a spoken description. `valueText` reports "Current arrangement" / "Preferred ... arrangement" / "Not applied".

## Trace 3 — Binding correctness

See the binding audit table above. All toggles/pickers route through `AppState` setters that call `updatePreferences`, which compares, persists to `prefs.preferences`, and republishes `preferences` (`App/AppState.swift:470-480`). `restoreDefaultPreferences` resets the whole payload and calls `shortcutsDidChange` (`:482-487`). Shortcut edits are draft-based and only persist on `Apply` (`Views/ShortcutSettingsView.swift:180-184`), which is the intended transactional model.

## Trace 4 — Shortcut recording (`ShortcutSettingsView`)

- Monitor lifecycle: `startRecording` calls `stopRecording()` then `NSEvent.addLocalMonitorForEvents(matching: [.keyDown])` (`:263-288`); `stopRecording` removes and nils it and clears `recordingAction` (`:290-296`); `onDisappear` calls `stopRecording` (`:89-91`). Every Record/Cancel path goes through these. (F-4 notes the tab-switch gap.)
- Key/modifier mapping: `carbonModifiers(from:)` intersects `.deviceIndependentFlagsMask` and ORs the four Carbon masks (`:303-312`); recording requires `modifiers & ~shiftKey != 0` (Shift alone rejected, beep) (`:270-273`); Escape (keyCode 53) cancels (`:267-269`). Key code stored as `UInt32(event.keyCode)`; labels resolved via `KeyboardShortcut.keyLabel` (`Models/KeyboardShortcut.swift`).
- Duplicate detection: `conflictingActions` groups enabled shortcuts by `"\(keyCode)-\(modifiers)"` (`:240-248`); disabled shortcuts are excluded. Matches `GlobalHotkeyService.findDuplicates` semantics (both use the Carbon modifier mask).
- Disabled-shortcut editing: `enabledBinding` reads `draft[action]?.isEnabled` and on set recreates the shortcut with the new flag (`:230-236`); a disabled shortcut can still be re-recorded, which sets `isEnabled: true`.
- VoiceOver: button label switches between "Cancel shortcut recording for ..." and "Record a new shortcut for ..." (`:123-128`); the shortcut Text's label becomes "Recording, press a key combination" while recording (`:109-112`); footer status text announces "Press the key combination now. Press Escape to cancel." (`:188-190`).

## Trace 5 — Accessibility

- Preset labels: all four `ArrangementPreset` cases have `accessibilityDescription`, used by `PresetGridView` cells (`Views/PresetGridView.swift:78`) and the Arrangements settings rows (`Views/ArrangementSettingsView.swift:95`). Undo button folds the visible key into the spoken label (`Views/MenuBarView.swift:153`, `undoAccessibilityLabel` `:176-182`). Command buttons fold shortcut text into their label (`Views/ArrangementControlsView.swift:118-119`, `accessibilityText` `:122-126`).
- Status is never color-only: `ConnectionStatusInfo` pairs a symbol + title + detail; the header dot is `accessibilityHidden` and the text "Status: ..." is the spoken label (`Views/MenuBarView.swift:50-60`); `DisplayStatusView`, `InlineErrorMessage`, `InlineConfirmationMessage` all combine symbol + text and expose a combined label.
- Non-color channels: built-in vs external differ by fill (`controlBackgroundColor` vs `accentColor.opacity(0.22)`) and by the `Mac`/`Ext` marker (F-3); primary is a star plus spoken "primary".
- Hidden-from-VO elements: `AppIconView`, header status dot, preferred badge, active checkmark, primary star, visible shortcut captions (`accessibilityHidden(true)`).
- Reduce Motion: `MenuBarView` and `DisplayPreviewView` gate `.animation` on `accessibilityReduceMotion`; `StatusItemCoordinator` gates `popover.animates` on `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` (checked at open). Sheet/confirmation dialog not gated (F-8).
- Focus/keyboard navigation: no explicit focus management exists in the popover or Settings tabs; reliance on SwiftUI's default tab order. Not verified as a defect, but there is no `@FocusState`/focus restoration on tab switch or popover reopen.

## Verified correct (summary)

- Preview geometry handles negative origins, preserves aspect ratio, and guards empty/zero-size inputs.
- All toggles/pickers/buttons bind to the correct `AppState`/preference field; no persist-to-wrong-field found.
- Shortcut monitor is installed/removed on record/cancel/disappear; modifier mapping and duplicate detection match the Carbon service.
- All four presets, Undo, and command buttons expose descriptive accessibility labels including shortcut text.
- Status is conveyed by text + symbol, not color alone; Reduce Motion gates the main transitions.

## Top findings

1. **F-1** — inverted vertical-side mapping in `AppState.swapDisplays()` for custom layouts (High).
2. **F-2** — popover `contentSize` never recomputed after content grows (Medium).
3. **F-3** — compact marker floor leaves small rectangles color-only (Medium).

Pointer: full detail above; the inverted swap mapping (F-1) is the only logic error that changes applied geometry; the rest are layout/accessibility gaps.
