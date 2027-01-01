# The Valence Project · Flutter

**English** · [中文](README.zh-CN.md)

An offline-first pharmacokinetic / pharmacodynamic workbench for HRT and
psychoactive substances: simulate serum curves, calibrate them against real lab
results, watch tolerance and interactions, keep a dose journal — and record how
it actually felt, next to what was in your blood at the time.

Everything runs on your own device. No account, no analytics, no server.

> **Not medical advice.** This is a harm-reduction and self-observation tool,
> not a medical device. The models are deliberately simple approximations of
> published PK/PD data; individual physiology varies widely. Never use a curve
> from this app to decide a dose, and always consult a qualified clinician for
> medical decisions.

## At a glance

| | |
|---|---|
| Version | `3.0.0-alpha.8` |
| Platforms | Windows 10/11 · Android · iOS (unsigned builds) · Web (Wasm + JS) |
| Engine | [`valence_pkpd`](https://github.com/Mizauka/ValencePKPD) — pure Dart, GPL-3.0 |
| Design system | [`valance_ui`](https://github.com/Mizauka/ValanceUIFlutter) — MIT |
| Datasets | Empty by default (`§10.9`); optional standard library [`valence_drug_data_list`](https://github.com/Mizauka/ValenceDrugDataList) — 588 curated substances (no RCs), CC BY-SA 4.0 |
| App license | App & engine GPL-3.0 · data CC BY-SA 4.0 · UI package MIT |

## What it does

### Simulate

- One-compartment Bateman absorption, exact two-compartment eigenvalues, and a
  three-compartment depot cascade with repeated-root (confluent) limits.
- Routes: oral, sublingual (four hold-time tiers where declared), transdermal
  gel (three application sites where declared), patches (zero-order with a
  first-order fallback), IM depot with fast/slow fractions, IV bolus, and
  Widmark + Michaelis-Menten saturable alcohol elimination.
- Per-substance molecular weight, ester/salt equivalence, route-specific
  parameters, and allometric body-weight scaling (applied when declared by the
  dataset).
- Every dose event is pre-compiled into a time → amount function; a full
  multi-year history is re-simulated on edit in one pass.

### Calibrate

- Ratio calibration (point estimate) and an OU–Kalman model with RTS backward
  smoothing.
- Confidence bands (68 % / 95 % for OU–Kalman) overlaid on the simulated curve,
  with measured lab values as anchors.
- Calibration is per substance group, so a lab for one ester informs its whole
  family.

### Understand

- 445 drug–drug interaction rules across 50 substance classes (295 active alert
  rules including critical intra-class warnings, plus 150 lookup-only reference
  notes: 144 `lowRisk` rules and 16 rules whose `sources` are solely
  `UNVERIFIED`-marked, 10 of which are also `lowRisk` — greyed in the lookup
  table, never raising active alerts; mixed FDA/literature + `UNVERIFIED`
  rules still alert). Every rule carries its `sources` and a `reviewed_at` date;
  only classes from enabled journal groups are shown.
- Dose tiers (light / common / strong / danger), 24-hour cumulative dose load,
  and a high-risk guard on the dose form.
- Receptor-tolerance ODE (`dR/dt = kRec·(1−R) − kDown·S·R`) with recovery
  half-life, target occupancy for maintenance medications, and a tolerance
  timeline.

### Record

- Dose journal with routes, dose units, gel sites, patch wear windows, and
  sublingual tiers.
- Weekly plans with native reminders (15-minute catch-up window, keeps running
  while the app sits in the Windows tray) and an adherence guard.
- **Feelings**: valence / arousal / spread entries with contextual tags, frozen
  against a pharmacological snapshot taken at save time.
- Correlation between how a period felt and what the model says was active —
  plus 31 deterministic, locally evaluated advice rules (no LLM, no network).
- A privacy-sanitised weekly Markdown prompt you can copy into any external
  LLM yourself. The app never sends it.

### See it

- PK concentration chart, subjective effect chart, and tolerance timeline.
- Pixel-bucket decimation, pinch / wheel zoom, pan, scrubber, hover telemetry,
  dose ticks, lab markers, and CSV / JSON / TXT export (saved to a file, or
  copied to the clipboard when no file dialog is available).
- Three responsive tiers: desktop three-pane workbench, tablet dual 1–2 / 2–3
  split with a shared ratio, and a phone shell with push-drawer, floating dock,
  and draggable dock sheet.
- Four locales (zh-CN, zh-TW, en, ja); six standard palettes, a Monet seed
  generator with three harmony modes, nine Pride palettes, and Monet / Simple /
  OLED surface modes.

## Architecture

```
valence_app                    this repository (GPL-3.0)
├── valance_ui                 design system, charts chrome, gestures (MIT)
├── valence_pkpd               PK/PD, DDI, calibration, tolerance (GPL-3.0)
└── valence_drug_data_list     dev contract fixture & external standard library (code MIT, data CC BY-SA)
        └── contract-tested against valence_pkpd
```

The app depends on the three packages by **tagged Git refs**, never by path.
`melos.yaml` links them as a local workspace for development; `scripts/bump.*`
rewrites the refs before a release.

Inside the app:

```
lib/
  engine/        # re-export barrel for valence_pkpd
  features/      # feelings (domain / state / ui)
  i18n/          # 4 locales + domain message bundles
  services/      # platform bridges (IO, encrypted DB, external library loader)
  state/         # stores: engine, workbench, settings, colors, persistence
  ui/            # shell, panels, views, charts, widgets
test/            # engine, state, ui, architecture, contract, goldens
```

The engine is pure Dart with no Flutter import, so it runs under `dart test`,
in an isolate, or on a CLI. Fresh installs ship with zero built-in drugs
(`§10.9`); users import standardized external drug libraries (`valence_library.json`
via GitHub repository URL or local `.zip` / `.json`) or create custom drugs
directly. Reference datasets are validated in CI by a strict cross-package
contract test against the engine.

## Platforms

| Platform | Status | Notes |
|---|---|---|
| Windows 10/11 x64 | Released | Flutter-drawn title bar, native DWM shell, tray-resident reminders; minimum window 375 × 667 |
| Android | Released | `arm64-v8a` and `x86_64` APKs; system back, keyboard insets, safe areas |
| iOS | Test builds | Unsigned IPA for sideloading, built on a macOS runner; no App Store distribution yet |
| Web (Wasm + JS) | Released | Deployed to GitHub Pages; compiled with `--wasm` (CanvasKit JS fallback), encrypted IndexedDB via `sqlite3mc.wasm`; browser file import/export (no folder sync or OS notifications) |

## Build and run

Requirements: **Flutter 3.50.1 (stable) / Dart 3.14+**. Material 3 ships as the
`material_ui` package in this SDK line.

```bash
git clone https://github.com/Mizauka/ValenceClient.git
cd ValenceClient
flutter pub get
flutter run -d windows        # or a connected Android / iOS device
```

The three dependencies are fetched from their Git tags on first `pub get`.

### Android

Builds target Android SDK 36 (`platforms;android-36`, `build-tools;36.0.0`,
`ndk;28.2.13676358`, `cmake;3.22.1`), matching `.github/workflows/build.yml`
and the Flutter 3.50.1 stable toolchain.

```bash
flutter devices
flutter run -d emulator-5554
flutter build apk --release   # build/app/outputs/flutter-apk/app-release.apk
```

### Windows

```bash
flutter run -d windows
flutter build windows --release
```

<details>
<summary>Windows debug troubleshooting</summary>

If the build stops with
`PathAccessException: Creation of temporary directory failed` for
`%LOCALAPPDATA%\Temp`, the executable probably inherited a sandbox Low
integrity label. Reset the tree to Medium integrity and rebuild:

```powershell
icacls "<project>" /setintegritylevel "(OI)(CI)M"
icacls "<project>\build" /setintegritylevel "(OI)(CI)M" /T
flutter clean
flutter run -d windows
```

</details>

### Verify

```bash
flutter analyze
flutter test
```

Goldens are tagged `golden` and skipped in the default run because dates and
relative dose times are live. Refresh them with:

```bash
flutter test --run-skipped --update-goldens test/visual_snapshots_test.dart
```

CI runs `flutter analyze` and the full test suite in a `verify` job, and every
platform build depends on it. Tagged pushes (`v*`) publish Windows, Android,
unsigned iOS, and Web bundles to GitHub Releases; pushes to `main` deploy the
Web build to GitHub Pages.

## Data and provenance

Valence installs with an **empty drug catalog** (`§10.9`). You can import any
standardized drug library (`valence_library.json`, see `spec/30-dataset-and-ddi.md`
`§30.9`) from a GitHub repository URL or a local `.zip` / `.json` archive, or
create individual custom drugs offline. Imported libraries are stored locally in
the encrypted database so the app remains 100% offline-capable afterward.

The companion standard reference library
[`ValenceDrugDataList`](https://github.com/Mizauka/ValenceDrugDataList) ships
588 curated substances across 7 datasets (510 package inserts, zero research
chemicals / `black_zone`), strictly validated so every PK record carries positive
volume of distribution, half-life, absorption rate, and bioavailability:

| Dataset | Contents |
|---|---|
| `hrtDrugs.json` | HRT / endocrine substances (estradiol esters, CPA, bicalutamide, testosterone esters, progesterone, …) |
| `general/*.json` | Common OTC, supplements, and general prescription medicines |
| `journal/common_psychoactive.json` | Common psychoactive substances |
| `journal/prescription_psychiatric.json` | Psychiatric prescriptions |
| `journal/china_class2.json` / `china_class1.json` | Controlled clinical & classical scheduled reference entries |

Journal datasets are **opt-in** and carry explicit risk notices; the DDI checker
only exposes classes belonging to libraries and datasets you have enabled.

Model and data lineage, with thanks:

- [Oyama's HRT Tracker](https://github.com/SmirnovaOyama/Oyama-s-HRT-Tracker)
  (MIT, © 2025 Joseph Smirnova Oyama) — PK model structure and parameters.
- LaoZhong-Mihari's
  [HRT-Recorder](https://github.com/LaoZhong-Mihari/HRT-Recorder-PKcomponent-Test)
  — the original Swift PK implementation that the above ports and extends.
- [Transmtf-HRT-Tracker](https://github.com/TransmtfTeam/Transmtf-HRT-Tracker)
  (MIT, © 2025 Transmtf Team) — model reference.
- [PsychonautWiki](https://psychonautwiki.org/), TripSit, Wikipedia and
  Wikidata — substance data upstream of the journal dataset.
- [Transfeminine Science](https://transfemscience.org/),
  [hrt.mahiro.uk](https://hrt.mahiro.uk/) and
  [Oyama Journal](https://odyama.top/) — clinical and PK references.

The app is not affiliated with any of the projects above.

## Privacy

- No account, no analytics, no backend. Network requests happen only when you
  explicitly open a link or import/update an external drug library from a URL.
- User data and privacy-sensitive preferences are stored in a full-database
  encrypted Drift SQLite vault (`SQLite3MultipleCiphers`, with `sqlite3mc.wasm`
  + IndexedDB on Web), protected by a random 256-bit key in OS secure storage
  (or browser non-extractable WebCrypto key) plus an optional App Passphrase
  Lock. Only non-sensitive theme and locale boot keys remain in
  `SharedPreferences`. Folder sync writes to a directory you choose on desktop;
  there is no cloud component.
- The weekly AI prompt is assembled on-device and handed to the clipboard or a
  text file. Nothing is transmitted by the app.

## Status

`3.0.0-alpha.8` — alpha. The data envelope is versioned and older backups are
imported with a repair report, but until 1.0 expect occasional breaking changes
to storage, parameters and UI. Builds are unsigned; no store distribution yet.

Issues and reproduction reports are welcome — especially model corrections with
a source.

## License

- **Application code** — GNU GPL v3.0, see [`LICENSE`](LICENSE).
- **Reference datasets** — CC BY-SA 4.0, see [`LICENSE-DATA`](LICENSE-DATA).
- **Ecosystem packages** — GPL-3.0 (`valence_pkpd`); MIT (`valance_ui` and
  the code of `valence_drug_data_list`).
- **Third-party notices** — [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md).
