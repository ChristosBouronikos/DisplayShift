# Architecture

DisplayShift is a small app with a deliberately strict separation between
**decision logic** (pure Swift, no UI, no hardware) and **effects** (CoreGraphics,
Carbon, `SMAppService`, AppKit). Almost everything worth testing lives on the
pure side.

## Layers

```mermaid
flowchart TD
    subgraph UI["Views — SwiftUI"]
        Popover["MenuBarPopover"]
        Settings["SettingsWindow<br/>(General · Arrangements · Shortcuts · Displays · About)"]
    end

    StatusItem["StatusItemCoordinator<br/>NSStatusItem + NSPopover"]

    AppState["AppState<br/>@MainActor ObservableObject"]

    subgraph Contracts["Service protocols<br/>Models/ServiceProtocols.swift · Services/SupportingProtocols.swift"]
        P1["DisplayProviding"]
        P2["ArrangementApplying"]
        P3["PreferencesStoring"]
        P4["ArrangementRestoring"]
        P5["HotkeyManaging"]
        P6["LoginItemManaging"]
        P7["DiagnosticsProviding"]
    end

    subgraph Services["Services — side effects"]
        CG["DisplayDiscoveryService ·<br/>DisplayConfigurationService<br/>discovery · snapshot · transaction"]
        HK["GlobalHotkeyService<br/>Carbon RegisterEventHotKey"]
        Login["LaunchAtLoginService<br/>SMAppService"]
        Prefs["PreferencesService"]
        Monitor["DisplayMonitoringService<br/>CG callbacks · NSWorkspace"]
        Diag["DiagnosticsService<br/>OSLog · text report"]
    end

    subgraph Pure["Engine + Models — no UI, no hardware"]
        Engine["DisplayLayoutEngine<br/>ArrangementDetector<br/>GeometryValidator<br/>ArrangementPolicy"]
        Models["Value types<br/>DisplayInfo · DisplaySnapshot<br/>DisplayPreferences · KeyboardShortcut<br/>DisplayArrangement · ConnectionState"]
    end

    System["macOS frameworks<br/>CoreGraphics · Carbon · ServiceManagement · AppKit"]

    Popover --> AppState
    Settings --> AppState
    StatusItem --> AppState
    AppState --> Contracts
    Contracts --> Services
    Services --> System
    Services --> Engine
    AppState --> Engine
    Engine --> Models
    Services --> Models
```

**Dependency rule.** Arrows point one way only: Views → AppState → protocols →
Services → system frameworks. `Engine/` and `Models/` depend on Foundation and
CoreGraphics types (`CGPoint`, `CGRect`, `CGDirectDisplayID`) but never on
AppKit, SwiftUI, or a service. They can be compiled and tested in isolation.

`AppCoordinator` owns the dependency graph: it constructs the concrete services,
injects them into `AppState`, and starts monitoring. Nothing constructs its own
dependencies, which is what makes the test doubles possible.

## Modules

| Path | Responsibility | Key types |
| --- | --- | --- |
| `App/` | Entry point, composition root, menu-bar plumbing | `DisplayShiftApp`, `AppCoordinator`, `StatusItemCoordinator`, `AppState` |
| `Models/` | Pure value types, service contracts, user-visible errors | `DisplayInfo`, `DisplaySnapshot`, `DisplayPreferences`, `UserDefaultsPreferencesStore`, `KeyboardShortcut`, `ArrangementPreset`, `DisplayArrangement`, `AlignmentMode`, `ConnectionState`, `DisplayConfigurationError`, `DisplayProviding`, `ArrangementApplying`, `PreferencesStoring`, `ArrangementPolicy` |
| `Engine/` | Geometry, detection, validation — pure functions | `DisplayLayoutEngine`, `ArrangementDetector`, `GeometryValidator` |
| `Services/` | All side effects: reading displays, applying configurations, hotkeys, login item, preferences, monitoring, diagnostics | `DisplayDiscoveryService`, `DisplayConfigurationService`, `DisplayMonitoringService`, `GlobalHotkeyService`, `PreferencesService`, `LaunchAtLoginService`, `DiagnosticsService` |
| `Views/` | SwiftUI popover and settings UI | Popover view, 2×2 preset grid, live preview, settings tabs |
| `Resources/` | `Info.plist`, asset catalogue | — |
| `Tests/` | XCTest unit tests and doubles | `DisplayLayoutEngineTests`, `ArrangementDetectorTests`, `GeometryValidatorTests`, `PreferencesTests`, `TestDoubles` |

XcodeGen compiles only the folders listed in `project.yml`: the app target
lists `App`, `Models`, `Engine`, `Services`, `Views`, and `Resources`, and the
unit-test target lists `Tests`. A folder that is not listed is not compiled, so
any new top-level folder — or one not yet added to the manifest — must be added
to `project.yml` and the project regenerated.

`Info.plist` sets `LSUIElement` to `false`. `AppDelegate` owns a regular main
window through `MainWindowCoordinator`; clicking the Dock icon reopens it.
The menu-bar item remains a second entry point. Settings uses one explicitly
owned `NSWindowController`, reopened by both gear buttons and the Command-comma
menu command; it does not depend on the legacy SwiftUI Settings selector. Connection problems appear
inside the main window rather than opening a separate status window.

## Multiple-display editor

`MainWindowView` has Single External, Multiple Externals and About tabs. The default
is selected from the active external count, switching to the editor when a
second external appears. The single-external controls and shortcuts reject
larger setups instead of moving only a subset of the displays.

`MultiDisplayLayout` holds an immutable baseline and mutable preview values.
It handles edge snapping, 90-degree rotation and placement buttons with no
hardware calls. Validation requires finite coordinates, one anchored primary,
no overlap and an edge-connected graph. The primary is not draggable and the
built-in panel cannot be rotated. `DisplayLayoutEditorView` is shared by both arrangement tabs. It selects
monitors by click or picker and keeps edits local until Apply. Single External
also offers a compact Quick Presets menu that stages positions using the
current draft sizes and rotations. A changed display inventory
or live layout invalidates the draft.

`ArrangementApplying.apply` returns the actual pre-change `DisplaySnapshot`
captured on the configuration queue after verification succeeds. AppState no
longer captures a separate snapshot. Custom apply checks the draft baseline,
preflights rotations, rotates requested externals with bounded verification,
and configures every display origin together. Restore and the single rollback
attempt use all captured displays. Identity, activity, role, compatible size,
rotation and primary checks protect all paths; changed runtime IDs are stale.

`DisplayRotationBridge` loads MonitorPanel dynamically and checks its methods
before using the private orientation setter. Failures are explicit. This is
the only private system interface, isolated behind injectable rotation closures
in `DisplayConfigurationService`; it is not an App Store distribution path.
The public CoreGraphics configuration APIs still handle all origins.

## State model

`AppState` is the single `@MainActor` observable source of truth for the UI. It
distinguishes several kinds of "current arrangement", because they answer
different questions and must not be conflated:

| State | Meaning | Mutability |
| --- | --- | --- |
| **Current arrangement** | The arrangement actually in effect, verified from live display rectangles. One of the four presets, `.custom`, or `.unavailable`. | Replaced only after a successful apply or a verified system change |
| **Current orientation** | `horizontal` / `vertical` / unknown, inferred from the rectangles when the arrangement is custom | Derived |
| **Preferred H/V presets** | What Toggle should target for each orientation | User settings |
| **Last-used H/V presets** | What was applied most recently per orientation, when "remember last used" is on | Updated on success |
| **Previous snapshot** | Full `DisplaySnapshot` (all displays, origins, primary ID) captured immediately before the last change; the Undo source | Replaced per change |
| **Pending request** | The preset/alignment currently being applied, if any | In flight only |
| **Connection state** | `ready`, `builtInOnly`, `externalOnly`, `mirrored`, `unsupportedMultipleDisplays`, `reconfiguring`, `error` | Derived from displays and in-flight work |
| **Last error** | The most recent `DisplayConfigurationError`, if any | Cleared on success or user dismissal |

### Detection, not memory

The current arrangement is **detected from the displays' actual frames**, never
assumed from what the app last asked for. `ArrangementDetector` takes the
built-in and external `DisplayInfo` values and tries every preset against both
possible primary displays and every alignment valid for the orientation. A
match requires origin and size agreement within 1 point. Anything else is
`.custom`; missing, inactive, or mirrored displays yield `.unavailable`.

This policy has two consequences:

1. Changes made in System Settings are reflected in the popover without the app
   having to be told.
2. A custom arrangement is never overwritten. At launch and after a reconnect,
   the app detects and displays the existing layout; it applies a preset only in
   response to a user command.

### Toggle and Swap policy

`ArrangementPolicy` is pure and separately testable:

- **Toggle** targets the preset for the *opposite* orientation. If the current
  arrangement is a preset, its orientation is known. If it is custom, the
  orientation is inferred from frame overlap: side-by-side displays share a
  vertical range but not a horizontal one, while stacked displays share a
  horizontal range but not a vertical one. A diagonal or ambiguous layout yields
  no orientation, and Toggle falls back to the horizontal preference (thus
  targeting the vertical preset). `unavailable` produces no target.
- **Swap** targets the reversed variant of the current preset, keeping the
  orientation. From a custom layout it needs an inferable orientation; if the
  orientation is ambiguous, Swap is disabled rather than guessing.
- "Preferred" resolves to the last-used preset for that orientation only when
  "remember last used" is enabled and a value exists.

## Configuration transaction

Applying an arrangement is a single guarded transaction. The service that
implements `ArrangementApplying` performs these steps in order:

1. **Refresh** the display list from hardware (never reuse a cached list).
2. **Validate the connection state**: presets require exactly one built-in and
   one external; the editor supports any two or more active, separate displays.
3. **Capture a snapshot** of every display's origin, size, and the primary
   display ID — this is the Undo source, and it is captured *before* anything
   changes.
4. **Resolve the request** into a concrete preset and alignment (preferred or
   last-used preset, requested alignment).
5. **Compute origins** with `DisplayLayoutEngine`, using logical sizes.
6. **Validate the geometry** with `GeometryValidator`: no overlap, adjacency
   within tolerance, alignment as requested, primary still at the origin,
   coordinates within `Int32` range.
7. **Begin** the configuration (`CGBeginDisplayConfiguration`).
8. **Configure the built-in display's origin** (`CGConfigureDisplayOrigin`).
9. **Configure the external display's origin**.
10. **Check every return code.** Any failure cancels the configuration and
    reports the corresponding `DisplayConfigurationError`; nothing is committed.
11. **Complete** the configuration — permanently, or session-only when the
    "permanent configuration" preference is off (`CGCompleteDisplayConfiguration`).
12. **Verify with a bounded wait**: re-read the displays a small, fixed number
    of times. There is no unbounded polling loop.
13. **Re-read the actual origins** after the change settles.
14. **Verify** that both origins match the request within tolerance and that the
    primary display did not move.
15. **Update state**: current arrangement, previous snapshot, last-used preset,
    and any error. On failure, attempt **one** rollback to the snapshot; never
    retry in a loop.

Two additional guards:

- **Concurrency**: only one transaction may be in flight. A second request
  while one is running is rejected with
  `DisplayConfigurationError.reconfigurationInProgress`.
- **Rollback is best-effort**: if the single rollback attempt also fails, the
  app reports the failure and leaves the system as it is. It does not thrash the
  display configuration.

Presets only configure origins. Editor rotation is a separate, explicitly
requested operation, verified before origins are committed. No path requests
changes to refresh rate, HDR, colour profile, brightness, mirroring or the
primary designation.

## Geometry

All values are **logical points** in the CoreGraphics global coordinate space,
never backing-store pixels. Let:

- `Wm × Hm` = built-in display size
- `We × He` = external display size

Each preset first places one display at `(0, 0)` and offsets the other. The
table shows the *relative* placement before normalization:

| Preset | Relative placement |
| --- | --- |
| Horizontal, external left | external `(0, 0)`, built-in `(We, (He − Hm) / 2)` |
| Horizontal, external right | built-in `(0, 0)`, external `(Wm, (Hm − He) / 2)` |
| Vertical, external above | external `(0, 0)`, built-in `((We − Wm) / 2, He)` |
| Vertical, external below | built-in `(0, 0)`, external `((Wm − We) / 2, Hm)` |

Alignment replaces the centering term on the cross axis, where *container* is the
display already placed at the origin and *other* is the second display:

- Horizontal: `top` → offset `0`; `bottom` → `containerHeight − otherHeight`.
- Vertical: `left` → offset `0`; `right` → `containerWidth − otherWidth`.
- `center` is the default for both.
- `top`/`bottom` are rejected for vertical presets and `left`/`right` for
  horizontal presets (`AlignmentMode.isValid(forHorizontal:)`).

### Normalization is mandatory

After the relative placement, the **primary display is forced to exactly
`(0, 0)`** by subtracting its origin from both displays. If the built-in
display is primary, the external display ends up at a negative x (left) or
negative y (above). This is expected and correct: the primary display owns the
global origin, and positioning must never change which display is primary.

### Rounding and tolerance

Origins are rounded to whole points (`.rounded()`). Validation and detection
allow a **1-point tolerance** for adjacency and alignment, absorbing rounding
and minor system adjustments. The validator checks, in order: size/range
validity, primary at origin, overlap, adjacency (flush edges), and alignment
against freshly computed expected origins.

### Validation rules

`DisplayLayoutEngine` rejects non-positive or non-finite sizes, alignments that
do not apply to the orientation, and any coordinate outside `Int32`. The
validator additionally rejects overlapping rectangles, gaps between displays,
diagonal (non-adjacent) placement, and a moved primary.

## Event-driven lifecycle

There is no timer and no polling.

- `CGDisplayRegisterReconfigurationCallback` reports display add/remove/mode
  changes and origin changes.
- `NSWorkspace` notifications cover wake and sleep.
- The app's screen-parameters notification covers AppKit-level screen changes.

Events are **debounced**. Each event carries a generation; newer events, sleep
and stop invalidate pending and already-running reads before main-actor
delivery. The refresh re-reads displays, re-detects the arrangement, and updates
the connection state and preview. Observers are removed on teardown.

## Testability

The design exists to make the interesting behaviour testable without hardware:

- **Pure engine.** Geometry, detection, validation, and toggle/swap policy are
  static/pure functions over value types. Tests feed them sizes and frames and
  assert exact origins or classifications.
- **Protocol seams.** `DisplayProviding`, `ArrangementApplying`, and
  `PreferencesStoring` isolate hardware and persistence. `TestDoubles.swift`
  provides `MockDisplayProvider`, `InMemoryPreferencesStore`, and helpers that
  build display pairs from engine output.
- **Injectable CoreGraphics primitives.** The display service takes its
  CoreGraphics calls through injectable seams so transactions and failure paths
  can be exercised without touching the real display configuration.
- **Isolated preferences.** `UserDefaultsPreferencesStore` accepts a
  `UserDefaults` instance and key, so tests use a throwaway suite and never
  touch `.standard`.

## Performance

- Event-driven updates; the app does no work while idle.
- Display lists are re-read on demand, not cached across reconfigurations.
- Applying an arrangement is a handful of CoreGraphics calls plus a bounded
  verification, not a search or a loop.
- The app has no network stack, no analytics, and no background tasks. The
  target is under 50 MB of idle memory.
