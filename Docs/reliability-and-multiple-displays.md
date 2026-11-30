# Reliability and multiple displays

Approved scope: the existing single-external workflow remains the first tab.
A second tab edits all active displays, selects external monitors, rotates
them between portrait and landscape, and moves them in a scaled preview.
Detecting more than one external monitor selects that tab automatically.
Edits remain a draft until Apply; Undo restores the full pre-change layout.

Keep the current SwiftUI/AppKit structure and built-in two-display engine.
Use a separate pure model for free placement rather than extending the four
two-display presets. The primary display stays anchored at the origin.
Reject overlapping or disconnected layouts, stale drafts and changed display
identities. Rotation uses a checked, isolated MonitorPanel bridge because the
public CoreGraphics configuration APIs cannot set rotation.

Implementation and verification:

1. Return Undo's snapshot from the configuration transaction. Test a layout
   change between the UI read and the transaction read (RED, then GREEN).
2. Share identity, size, activity, rotation and primary checks across restore,
   verification and rollback. Test changed displays before any rollback.
3. Add a pure multi-display draft model: move/snap, rotate, normalize primary,
   and validate connected geometry. Test mixed sizes, negatives, overlap,
   disconnected screens and unchanged built-in rotation.
4. Extend the transaction service to apply the whole draft and restore all
   displays, including rotations. Inject rotation for tests; verify every
   affected display and attempt one rollback after a partial failure.
5. Use the main window for connection status, add the two tabs and interactive
   editor, and keep single-display shortcuts from moving a subset of a larger
   setup. Provide selection, rotation, placement buttons, Apply, Revert and Undo.
6. Give each monitoring event a generation; invalidate deliveries on newer
   events, sleep and stop. Exercise superseded deliveries without hardware.
7. Regenerate the Xcode project, run the complete XCTest suite and Release
   build, inspect the native window, and update README/architecture/testing.

Hardware checks remain separate: actual portrait/landscape support, dragging
across several physical monitors, hot unplug, sleep/wake, primary preservation
and rollback require the corresponding connected hardware. Tests use injected
configuration and rotation functions and never move physical displays.

Progress: implementation and the independent review fix pass are complete.
The final suite passed 179 tests with zero failures. Native preview checks
covered both tabs, rotation, placement, drag, validation, Revert and the
built-in/primary restrictions without changing physical display settings.
See TESTING.md for exact commands, logs and remaining hardware gates.

Review decisions: rollback only reverses submitted rotation requests;
unrelated rotation/movement invalidates the operation. Accepted requests
that time out receive an explicit compensating request, but recovery remains
unconfirmed because the private API has no completion/cancellation contract.
Failed drafts survive when their live baseline is unchanged. Sleep suppresses
all deliveries until wake. Duplicate display labels and ABI guards are tested.


## Follow-up: consistent editor and author details

Both arrangement tabs use one DisplayLayoutEditorView. Single External has
compact preset staging rather than the old static preview and large preset
grid. Staging uses current draft rotation/size and preserves the baseline;
Apply continues to honor remember-last-used preferences.

Settings now owns one native window and is opened by the gear buttons and
Command-comma. The main heading and title read “DisplayShift by Bouronikos
Christos”; the third tab is About, with the exact website, email and PayPal
links supplied by the author. Info selects that tab. Diagram labels use
“centered” and are checked after SVG rendering, including clipping.

The follow-up suite passes 183 tests. See TESTING.md for current logs and
native verification, alongside the explicitly separate physical-display gates.
