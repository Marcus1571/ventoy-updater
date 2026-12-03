# CHANGELOG

## 0.1.1 — 2026-12-03

Compile-loop fixes from the first Mac build attempt (macOS 27.2 toolchain), still
unverified against a clean build:

- `Sources/ventoy-updater-app/main.swift` — top-level code is outside any actor
  context; entry now wrapped in `MainActor.assumeIsolated { … }` (fixed "call to
  main actor-isolated initializer 'init()' in a synchronous nonisolated context").
- `Sources/ventoy-updater-app/AppDelegate.swift` — marked `@MainActor` (it
  initializes the `@MainActor` AppModel in its stored property).
- `Sources/ventoy-updater-app/AppModel.swift` — `promptReplace` de-`nonisolated`:
  NSAlert `addButton`/`runModal` are MainActor-isolated, so the function must be too.
- `STATUS.md` — rewritten for the Claude Code handoff (compile history, handoff
  notes, shipped scope).

## 0.1.0 — 2026-12-03

First release. Authored headless; **never compiled** — first Mac-side step is
`swift build -c release` (see AGENTS.md).

- `Sources/VentoyUpdaterCore/` — new: domain core. `Models.swift` (ParsedISO,
  UpdateCandidate, UpdateState, VentoyVolume), `Version.swift` (numeric-aware
  comparison), `Regex.swift` (NSRegularExpression helpers), `DistroCatalog.swift` +
  `Resources/Catalog.json` (9 rules: 8 checked distros + parse-only Windows),
  `ISOParser.swift` (name → OS/version/arch/variant), `VentoyDisk.swift` (discovery via
  `VTOYEFI` partition check, ISO listing), `UpdateChecker.swift` (listing / fedoraReleases /
  tailsLatest checkers, Ubuntu LTS dir filter, arch filtering), `Downloader.swift`
  (streaming download onto the volume, size + sha256 verify, replace / keepBoth),
  `Logger.swift` (os_log + `~/Library/Logs/ventoy-updater.log`).
- `Sources/ventoy-updater-app/` — new: GUI (main, AppDelegate, AppModel, AppView).
  Rescan, check-all, per-row Download with progress, Replace / Keep both dialog.
- `Sources/ventoy-updater-cli/` — new: `list`, `check`, `download <index> [--replace]`.
- `Scripts/make-bundle.sh` — new: release build + app bundle assembly, ad-hoc signed.
- Docs — new: AGENTS, STATUS, findings, KB, README, LICENSE (MIT).
