![DisplayShift. Control–Option–S swaps the MacBook from the left of an external monitor to the right.](assets/displayshift.svg)

**Moved your MacBook to the other side of your monitor?** Press **Control–Option–S** to swap sides. Your pointer now crosses the edge where the two screens meet.

**DisplayShift** is a free, open-source Mac menu bar app. Use shortcuts for four common layouts or drag several monitors into place in the layout editor.

<p align="center">
  <strong><a href="https://github.com/ChristosBouronikos/DisplayShift/releases/download/v1.0.0/DisplayShift-1.0.0.dmg">Download DisplayShift 1.0.0 (DMG)</a></strong><br>
  Apple silicon · macOS 13 Ventura or later
</p>

## Set up your displays

1. Open the DMG, drag **DisplayShift** into Applications and launch it. Version 1.0.0 is ad hoc signed and unnotarized, so macOS may show a warning.
2. Connect an external monitor and set it to **extend** your desktop. Turn off mirroring.
3. Click DisplayShift in the menu bar. Choose **Swap** to exchange positions or **Toggle** to switch between horizontal and vertical layouts. Your primary display stays the same.

## Keyboard shortcuts

Hold **Control** (⌃) and **Option** (⌥), then press the letter shown. You can change these shortcuts in **Settings → Keyboard Shortcuts**.

| Keys | Action | Result |
| --- | --- | --- |
| `⌃⌥S` | Swap | Reverse left and right, or above and below. |
| `⌃⌥D` | Toggle | Switch between side by side and stacked. |
| `⌃⌥H` | Horizontal | Apply your preferred side-by-side layout. |
| `⌃⌥V` | Vertical | Apply your preferred stacked layout. |
| `⌃⌥Z` | Undo | Restore the previous layout, including rotations. |

<details>
<summary><strong>See all four layouts and how Swap and Toggle work</strong></summary>

![Swap exchanges the two positions within a row. Toggle switches between the side-by-side and stacked rows.](Docs/img/arrangements-map.svg)

The external monitor can sit to the left, right, above or below the built-in display. **Toggle** uses your preferred position in the new orientation. Enable **Remember last used display positions** in Settings to use your most recent choice instead.

</details>

## Arrange several monitors

Open **Multiple Externals** in the main window. Drag the displays into position or use the placement buttons. Keep the primary display in place and make sure every screen touches another along an edge without overlapping.

- **Rotate 90°** turns an external display in the preview.
- **Apply Layout** makes the draft live. **Revert Preview** discards it.
- **Undo** restores the last layout if the same displays are still connected.

The four presets require the built-in screen and one external monitor. For larger setups, use the editor.

## Privacy and limitations

DisplayShift works **offline**. Preferences stay on your Mac. The app makes no network requests and collects no analytics or telemetry. [Privacy details](PRIVACY.md)

DisplayShift needs at least two active screens in extended mode. Rotation relies on a private macOS interface and may be unavailable on some monitors or macOS versions. Physical multi-monitor setups, including closed-lid configurations, still need testing. macOS may move windows when the layout changes.

<details>
<summary><strong>Build from source and run the tests</strong></summary>

For a source build, install Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen#installing). Run these commands from the repository root.

```sh
xcodegen generate
Scripts/build.sh
open build/Build/Products/Release/DisplayShift.app
```

Run the automated tests with `xcodebuild -project DisplayShift.xcodeproj -scheme DisplayShift test`. They use test doubles for display changes. See the [hardware checklist](DEVELOPMENT.md#manual-hardware-test-checklist) for physical monitor testing.

[Development](DEVELOPMENT.md) · [Architecture](ARCHITECTURE.md) · [Testing](TESTING.md) · [Binary redistribution](DEVELOPMENT.md#distributing-gpl-30-builds)

</details>

[Release notes](https://github.com/ChristosBouronikos/DisplayShift/releases/tag/v1.0.0) · [Report an issue](https://github.com/ChristosBouronikos/DisplayShift/issues) · [GPL v3 or later](LICENSE)

---

Copyright © 2026 [Christos Bouronikos](https://cbouronikos.com/)

<p align="center">
  <a href="mailto:cbouronikos@uth.gr"><img src="assets/email.svg" width="4%" height="20" align="absmiddle" alt="">&#8239;Email</a>&nbsp;
  <a href="https://www.linkedin.com/in/christosbouronikos"><img src="assets/linkedin.svg" width="4%" height="18" align="absmiddle" alt="">&#8239;LinkedIn</a>&nbsp;
  <a href="https://paypal.me/christosbouronikos"><img src="assets/paypal.svg" width="4%" height="20" align="absmiddle" alt="">&#8239;Support&#8239;my&#8239;work</a>
</p>
