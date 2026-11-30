# Privacy

DisplayShift is a local utility. It does not collect, transmit, or sell any
data.

## Network

DisplayShift makes no network requests. There is no update checker, no crash
reporting, no analytics, and no telemetry. The app runs entirely offline and
will behave identically with networking disabled.

## Data it stores

- **Preferences** — your arrangement choices, alignment modes, keyboard
  shortcuts, and general settings are stored locally in `UserDefaults` under
  `com.displayshift.preferences`. They never leave the machine.
- **Nothing else** — the app keeps its working state (current arrangement,
  previous snapshot for Undo) in memory only. It does not write a history or a
  database to disk.

## Logging

DisplayShift uses `OSLog` (subsystem `app.displayshift`) for development and
troubleshooting messages. Those messages go to the system log, which macOS
manages; the app never exports, uploads, or retains its own log files.

## Diagnostics report

The **Displays** settings tab can generate a plain-text diagnostic report
(display IDs, names, sizes, origins, connection state). The report exists only
in memory until you explicitly copy it. It leaves the machine only if you paste
it somewhere yourself.

## Permissions

DisplayShift requests no privacy-sensitive permissions:

- No Accessibility access
- No Screen Recording
- No Input Monitoring
- No Full Disk Access
- No administrator or root privileges

Moving displays with CoreGraphics (`CGConfigureDisplayOrigin` and friends) is a
standard user-level capability. It does not require privilege escalation, and
the app does not ask for it.

Global keyboard shortcuts are registered with Carbon's
`RegisterEventHotKey`, which also needs no special permission.

## Launch at login

If you enable **Launch at login**, DisplayShift registers itself with
`SMAppService`, macOS's supported login-item mechanism. macOS shows the item in
System Settings → General → Login Items, where you can disable it. This is a
local registration only; no data is sent anywhere.

## Contact

Questions about privacy can be raised as an issue in the project repository.
