# DisplayShift — Engine & Models Audit

**Scope (read-only):** all 9 files in `Models/` and all 3 files in `Engine/`. Views, Services and App wiring were deliberately not audited (covered by other reviewers). No source files were modified.

**Reference:** the authoritative spec excerpts supplied with the audit request (§3, §4, §4.6, §4.7, §5, §6, §12, §14).

**Overall:** the layout math, detection logic, state enums, error coverage and snapshot model are faithful to the spec. No BLOCKER or MAJOR correctness defects were found in the audited files. The items below are interpretive/edge-case observations, not broken core behaviour.

---

## 1. Spec compliance checklist

### §3 / §6 — Arrangement presets & math

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 1 | `horizontalExternalLeft`: external (0,0); built-in (We, (He−Hm)/2); top 0, bottom He−Hm | ✅ | `DisplayLayoutEngine.swift:52-57` sets `external=(0,0)`, `builtIn=(We, verticalOffset(...))`; `verticalOffset` at `:94-103` returns 0 / (He−Hm)/2 / He−Hm for top/center/bottom. |
| 2 | `horizontalExternalRight`: built-in (0,0); external (Wm, (Hm−He)/2); top 0, bottom Hm−He | ✅ | `DisplayLayoutEngine.swift:58-63`; offsets at `:94-103` with `containerHeight=Hm, otherHeight=He`. |
| 3 | `verticalExternalAbove`: external (0,0); built-in ((We−Wm)/2, He); left 0, right We−Wm | ✅ | `DisplayLayoutEngine.swift:64-69`; `horizontalOffset` at `:105-114` returns 0 / (We−Wm)/2 / We−Wm. |
| 4 | `verticalExternalBelow`: built-in (0,0); external ((Wm−We)/2, Hm); left 0, right Wm−We | ✅ | `DisplayLayoutEngine.swift:70-75`; same helper with `containerWidth=Wm, otherWidth=We`. |
| 5 | Normalize entire coordinate system so the existing primary stays at (0,0): `final = calculated − calculated-primary-origin` | ✅ | `DisplayLayoutEngine.swift:78-84`: `primaryOrigin` = chosen display's *calculated* origin, subtracted from both; `rounded()` at `:118-123`. |
| 6 | Displays may legitimately have negative coordinates | ✅ | `DisplayLayoutEngine.swift:13-16` documents it; e.g. case A in §3 yields external `(−545,−1440)`; `requireInRange` at `:136-149` accepts `Int32.min`. |
| 7 | Primary designation never changes due to positioning | ✅ (in scope) | Engine only computes origins; it never writes an `isPrimary` flag (`:27-90`). It accepts a `primary:` argument so the caller can preserve the current main display. Actual flag mutation lives in Services (out of scope). |
| 8 | Integer rounding of fractional coordinates; max centring discrepancy 1 logical unit | ✅ | `DisplayLayoutEngine.swift:118-123` rounds each coordinate after subtraction; a `.5` offset yields at most 0.5 pt discrepancy. Verified by hand in case C. |
| 9 | Validation: adjacent shared edge, no overlap, no gap, relevant axes centred | ✅ | `GeometryValidator.swift:47-50` overlap, `:52-55` flush shared edge, `:57-67` separated → gap / notAdjacent, `:72-87` centring via expected origins. |
| 10 | Validation: primary at (0,0) | ✅ | `GeometryValidator.swift:42-45` `primaryMoved` check (≤1pt tolerance). |
| 11 | Validation: coordinates fit Int32 | ✅ | `DisplayLayoutEngine.swift:18-20, 136-149` (`requireInRange` checks min/max of full frames); `GeometryValidator.swift:38-40, 111-116`. |
| 12 | Logical points only — never physical pixels (Retina/HiDPI) | ✅ | Engine takes `CGSize` in points and never reads `pixelSize` (`:27-90`); `DisplayInfo.swift:23-28` distinguishes `logicalSize` from `pixelSize`; test `DisplayLayoutEngineTests.swift:121-140` guards this. |
| 13 | Alignment modes: horizontal → top/center/bottom, vertical → left/center/right; center default | ✅ | `DisplayGeometry.swift:15-33` (`isValid(forHorizontal:)`); `DisplayLayoutEngine.swift:32` default `.center`; `:37-41` rejects invalid combos. |
| 14 | Invalid alignment/preset combos must be rejected | ✅ | `DisplayLayoutEngine.swift:37-41` throws `.invalidLayout`; unreachable enum fallbacks at `:99-101, 110-112`. |

### §12 — Arrangement detection

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 15 | Derived from ACTUAL display rectangles, not last action | ✅ | `ArrangementDetector.swift:4-8, 23-66` is a pure function of `builtIn.frame` / `external.frame`; no stored state consulted. |
| 16 | Exact preset match (≤1pt tolerance) → preset; anything else → custom; mirrored/missing → unavailable | ✅ | `:24-36` missing/inactive/mirrored/invalid → `.unavailable`; `:38-63` loops presets × primaries × valid alignments and compares frames via `framesMatch` (`:98-103`, tolerance `:16`); `:65` → `.custom`. |
| 17 | Orientation inference: side-by-side → horizontal, stacked → vertical, ambiguous/diagonal → nil | ✅ | `ArrangementDetector.swift:74-94`: x-overlap false + y-overlap true → horizontal; true+false → vertical; both true (overlap) or both false (diagonal) → nil. See NIT-1 for a degenerate-size caveat. |

### §4 — Toggle / Swap policy

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 18 | Toggle: horizontal ↔ vertical using preferred preset for target orientation | ✅ | `DisplayPreferences.swift:148-151` returns `verticalPreset`/`horizontalPreset` based on current orientation; `:177-190` resolve preferred values. |
| 19 | Toggle uses last-used preset for that orientation when "remember" enabled and available | ✅ | `DisplayPreferences.swift:177-182` and `:185-190`: `guard rememberLastUsed, let last = … else { preferred }`. |
| 20 | Toggle from custom → inferred orientation when unambiguous, else preferred horizontal | ✅ | `DisplayPreferences.swift:144-151`: `(orientation ?? .horizontal) == .horizontal`, then target is vertical; unavailable short-circuits at `:139`. |
| 21 | Toggle from unavailable → no target | ✅ | `DisplayPreferences.swift:139`. |
| 22 | Swap: reversed positions within CURRENT orientation, primary unchanged | ✅ | `DisplayPreferences.swift:164-166` returns `preset.reversedVariant`; `DisplayArrangement.swift:27-34` swaps only left↔right / above↔below, preserving orientation; no primary changes. |
| 23 | Swap from custom → orientation-inferred reversal, else no target (disabled) | ✅ (interpretive) | `DisplayPreferences.swift:168-173`: `guard let orientation else { return nil }`, then base preset for that orientation reversed. See MINOR-2 for a nuance about which preset is used as the base. |
| 24 | Swapping twice returns to initial preset | ✅ | `reversedVariant` is an involution (`DisplayArrangement.swift:27-34`); pure policy is deterministic, so preset → reversed → original. |
| 25 | Swap must not overwrite preferred arrangements unless remember-last-used enabled | ✅ (in scope) | The policy functions only *read* `prefs` (`DisplayPreferences.swift:148-190`); no mutation occurs here. Persistence of last-used values is in App/Services (out of scope). |

### §4.7 — Preferences

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 26 | Defaults: external left / MacBook right, external above / MacBook below, center alignment, remember-last-used off | ✅ | `DisplayPreferences.swift:30-34` (`preferredHorizontal=.horizontalExternalLeft`, `preferredVertical=.verticalExternalAbove`, both alignments `.center`, `rememberLastUsed=false`); `:50` `restoreDefaults = DisplayPreferences()`. |
| 27 | "Automatic center alignment enabled" has a direct data-model counterpart | ⚠️ | Center is the default via the two `AlignmentMode` fields (`DisplayPreferences.swift:32-33`), but there is no distinct `automaticAlignment` boolean anywhere in `Models/` or `Engine/`. If the spec means a separate toggle, it is absent; if it means "default = center", behaviour matches. See NIT-3. |
| 28 | Resetting prefs must NOT change the physical arrangement | ✅ (in scope) | `restoreDefaults` is a static value and `isCustomized` a pure comparison (`DisplayPreferences.swift:45-52`); the model applies no CoreGraphics change. Actual reset wiring is out of scope. |

### §12 — State model

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 29 | Arrangement enum: 4 presets + `custom` + `unavailable` | ✅ | `DisplayArrangement.swift:56-82` (all six cases present). |
| 30 | Connection states: ready, builtInOnly, externalOnly, mirrored, unsupportedMultipleDisplays, reconfiguring, error | ✅ | `ConnectionState.swift:4-19` exactly matches all seven. |

### §5 — DisplayInfo

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 31 | Runtime `CGDirectDisplayID`, persistent identifier, name, isBuiltIn/isExternal/isPrimary/isActive, global origin, logical W/H, backing pixels, refresh rate, scaling, mirroring, rotation | ✅ | `DisplayInfo.swift:13-35` (all fields), `:37` computed `isExternal`, `:39` `frame`, `:41-69` initializer. Comment `:11-12` explicitly states global logical points, never backing pixels. |

### §14 — Errors

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 32 | Built-in only | ✅ | `DisplayConfigurationError.swift:6, 26-27`. |
| 33 | No external | ✅ | `:8, 28-31` (`.externalOnly`, `.noExternalMonitor`). |
| 34 | Clamshell | ✅ | `:11, 36-37`. |
| 35 | Mirrored | ✅ | `:9, 32-33`. |
| 36 | >2 displays | ✅ | `:10, 34-35`. |
| 37 | Begin failed | ✅ | `:12, 38-39`. |
| 38 | Apply-origin failed | ✅ | `:13, 40-41` (includes display ID). |
| 39 | Complete failed | ✅ | `:14, 42-43`. |
| 40 | Unexpected arrangement after apply | ✅ | `:15, 44-45` (`.verificationFailed`). |
| 41 | Hotkey conflicts | ✅ | `:17-18, 48-51`. |
| 42 | Launch-at-login failure | ✅ | `:19, 52-53`. |
| 43 | All messages meaningful / user-presentable | ✅ | `:24-61` every case returns a human-readable `LocalizedError.errorDescription`. |

### §4.6 — Undo snapshot

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 44 | Snapshot stores display origins + primary before each successful change | ✅ | `DisplaySnapshot.swift:5-12`: `displays: [DisplayInfo]` (each carries `origin` at `DisplayInfo.swift:24`) plus `primaryID`; convenience accessors `:10-20`. |
| 45 | Restore must validate connected displays first (stale snapshot rejection) | ✅ (partial robustness) | `GeometryValidator.swift:95-103` checks count, non-empty, no mirroring, and all snapshot IDs still present; `.snapshotStale` message at `DisplayConfigurationError.swift:21, 56-57`. See MINOR-1: identity check relies only on the recyclable runtime ID. |

---

## 2. Findings table

| Severity | File:line | What's wrong | Spec ref | Suggested fix |
|---|---|---|---|---|
| **MINOR-1** | `Engine/GeometryValidator.swift:95-103` | `validateSnapshot` matches displays solely by runtime `CGDirectDisplayID`, which macOS may recycle after a display is unplugged/replaced. A snapshot can be accepted as "still valid" after the physical display changed; `persistentIdentifier`, `isActive` and sizes are ignored. | §4.6 "stale snapshot rejection" | Also compare `persistentIdentifier` (when available) and `logicalSize`, and require `isActive`. |
| **MINOR-2** | `Models/DisplayPreferences.swift:157-174` | From `.custom`, `swapTarget` reverses the *preferred/last-used* preset for the inferred orientation rather than reversing the side the external display actually occupies. If a custom layout puts the external on the opposite side from the preferred preset, "Swap" leaves it on the same side — not a true reversal. Behaviour is interpretation-dependent. | §4 "from custom → orientation-inferred reversal" | Infer the external's side from its origin vs. the built-in origin, pick the matching preset, then return its `reversedVariant`. |
| **NIT-1** | `Engine/ArrangementDetector.swift:74-94` | `inferOrientation` requires the shared-axis overlap to be `> tolerance` (1 pt). A legitimate side-by-side pair with a sub-1 pt shared extent (degenerate/thin frame) is reported as ambiguous (`nil`) instead of horizontal. Real monitors are far larger, so this is theoretical. | §12 "side-by-side → horizontal" | Use a smaller/zero threshold for the shared-axis check, or scale it relative to display size. |
| **NIT-2** | `Engine/ArrangementDetector.swift:38-63` | The matcher tries both `primary = .builtIn` and `.external` even though only one display is actually primary. This is harmless (translation invariance makes the duplicate consistent) but redundant work. | §12 detection | Optionally use `isPrimary` to short-list the primary role, keeping the other as a fallback. |
| **NIT-3** | `Models/DisplayPreferences.swift:30-42` | "Automatic center alignment enabled" is encoded only as `horizontalAlignment = .center` / `verticalAlignment = .center`; there is no explicit `automaticAlignment` flag. Data model cannot express "automatic" separately from a user-picked center. | §4.7 restore defaults | Add an explicit boolean if the spec requires a distinct mode; otherwise confirm "default = center" is the intended meaning. |

**No BLOCKER or MAJOR findings in `Models/` or `Engine/`.**

---

## 3. Correctness spot-checks (hand-traced)

Notation: Wm,Hm = built-in logical size; We,He = external logical size. All arithmetic uses the code path in `DisplayLayoutEngine.origins` (`:27-90`) and `rounded` (`:118-123`).

### Case A — `verticalExternalAbove`, **built-in primary**, Wm×Hm = 1470×956, We×He = 2560×1440

1. Pre-normalized per spec: external `(0,0)`; built-in `((We−Wm)/2, He) = ((2560−1470)/2, 1440) = (545, 1440)`.
2. Code (`:64-69`): `external=(0,0)`; `builtIn=(horizontalOffset(.center, 2560, 1470)=545, y:1440)` → `(545,1440)`. ✅ matches step 1.
3. Normalize (`:80-84`): `primaryOrigin = builtIn = (545,1440)`.
   - external: `(0−545, 0−1440) = (−545,−1440)` → rounded `(−545,−1440)`.
   - built-in: `(545−545, 1440−1440) = (0,0)`.
4. **Result: external `(−545, −1440)`, built-in `(0,0)`.**

> The prompt's suggested `−(1440−956)/2 = −242` for the external *y* is **not** what this preset specifies: −242 is the *vertical centring* offset used by the **horizontal** presets (see `verticalOffset`, `:94-103`). For `verticalExternalAbove`, centring is horizontal ((We−Wm)/2 = 545) and the vertical offset is the full external height He = 1440. The code is correct; the repo's own test agrees (`DisplayLayoutEngineTests.swift:63` expects `(−545,−1440)`).

### Case B — `horizontalExternalRight`, **external primary**, Wm×Hm = 1470×956, We×He = 2560×1440

1. Pre-normalized per spec: built-in `(0,0)`; external `(Wm, (Hm−He)/2) = (1470, (956−1440)/2) = (1470, −242)`.
2. Code (`:58-63`): `builtIn=(0,0)`; `external=(builtInWidth=1470, verticalOffset(.center, 956, 1440)=−242)` → `(1470,−242)`. ✅ matches step 1.
3. Normalize: `primaryOrigin = external = (1470,−242)`.
   - built-in: `(0−1470, 0−(−242)) = (−1470, 242)`.
   - external: `(1470−1470, −242−(−242)) = (0,0)`.
4. **Result: external `(0,0)`, built-in `(−1470, 242)`.**
5. Centring sanity: external y ∈ [0,1440] → centre 720; built-in y ∈ [242,1198] → centre 720. ✅ Perfectly centred; discrepancy 0.
6. Matches `DisplayLayoutEngineTests.swift:82` (built-in `(−1470, 242)`).

### Case C — fractional centring + rounding: `horizontalExternalLeft`, **built-in primary**, Wm×Hm = 1000×801, We×He = 2000×1000

1. Pre-normalized per spec: external `(0,0)`; built-in `(We, (He−Hm)/2) = (2000, (1000−801)/2) = (2000, 99.5)`.
2. Code: built-in `(2000, 99.5)` via `verticalOffset(.center, 1000, 801)`. ✅
3. Normalize: `primaryOrigin = builtIn = (2000, 99.5)` → external `(−2000, −99.5)`, built-in `(0,0)`.
4. Rounding (`:118-123`): `(−99.5).rounded() = −100` (default `.toNearestOrAwayFromZero`) → external `(−2000, −100)`.
5. Centring check: external centre y = −100 + 1000/2 = 400; built-in centre y = 0 + 801/2 = 400.5 → discrepancy **0.5 ≤ 1**. ✅ Spec's 1-unit ceiling satisfied.
6. Int32 range check (`:136-149`): all frame min/max values `≪ 2³¹`. ✅

**Conclusion:** every traced case matches the spec formulas exactly; no arithmetic blocker.

---

## 4. What's solid

- **Preset math is correct and general.** All four formulas, including top/bottom/left/right variants, are implemented faithfully (`DisplayLayoutEngine.swift:51-76`) and the centring helper pair (`:94-114`) is cleanly separated from the preset switch.
- **Normalization is done right:** subtract the calculated primary origin, then round (`:78-84, 118-123`); negative coordinates are expected and explicitly supported, and the primary always lands exactly at (0,0).
- **Robust input validation:** non-finite/non-positive sizes (`:127-134`), invalid alignment combos (`:37-41`), and Int32 overflow (`:18-20, 136-149`) are all rejected with `.invalidLayout` before any geometry is produced.
- **Detection derives from live rectangles, not history** (`ArrangementDetector.swift:4-8, 23-66`), normalizes by the actual primary origin before comparing, and uses a consistent 1 pt tolerance across detection and validation (`:16` vs `GeometryValidator.swift:16`).
- **Pure, testable separation:** layout, validation, detection and Toggle/Swap policy are all stateless enums/structs with no CoreGraphics calls in the engine, which makes the spec rules directly unit-testable.
- **Complete, well-worded error taxonomy** (`DisplayConfigurationError.swift:5-61`) and exact state enums (`ConnectionState.swift:4-19`, `DisplayArrangement.swift:56-82`).
- **`DisplayInfo` covers every §5 field**, with an explicit comment (`DisplayInfo.swift:11-12`) that geometry is logical points and never backing pixels.
- **Undo snapshot exists with a validation gate** (`DisplaySnapshot.swift:5-12`, `GeometryValidator.swift:95-103`) and a dedicated stale error message.
