# AGENTS.md — ventoy-updater

Read `GOVERNANCE.md` and `USER.md` from their working copy (the operator's private
`governance` repository; see `GOVERNANCE.md`'s "The two fixed, universal files"
section) at the start of any session in this project; they hold the operator's
cross-project defaults. This file governs when those two disagree on a project-specific
fact; general defaults yield to this project's own documented specifics, except
cross-cutting principles (secrets handling, destructive-action caution, and the like),
which still apply everywhere regardless of project.

## What this is

A native macOS app (SwiftPM, no Xcode project) that scans a mounted Ventoy USB disk,
parses each ISO into OS / version / architecture / variant from its file name, checks
each distro's official source for a newer release, downloads the new ISO **directly
onto the Ventoy volume** (never the Mac's own disk), and finally offers Replace
(old ISO removed, new one in place) or Keep both.

## Layout

- `Sources/VentoyUpdaterCore/` — Foundation-only domain core, importable by app and CLI.
  - `DistroCatalog.swift` + `Resources/Catalog.json` — the data-driven rules.
  - `UpdateChecker.swift` — three verified source kinds: `listing` (HTML directory
    listing, optional two-stage version-dir walk), `fedoraReleases` (releases.json),
    `tailsLatest` (latest.json).
  - `VentoyDisk.swift` — volume discovery via `diskutil` (a volume is Ventoy when its
    whole disk carries a `VTOYEFI` partition).
  - `Downloader.swift` — streaming download into a hidden `.ventoy-updater-tmp/` on the
    volume, size + sha256 verification, `replace` / `keepBoth`.
- `Sources/ventoy-updater-app/` — AppKit/SwiftUI GUI (`main.swift` + AppDelegate +
  AppModel + AppView).
- `Sources/ventoy-updater-cli/` — scriptable companion (`list`, `check`, `download`).
- `Scripts/make-bundle.sh` — Mac-side: builds release and assembles `Ventoy Updater.app`.
- `Scripts/make-icon.swift` — renders the app iconset at build time (called by
  make-bundle.sh); the Ventoy logo it uses is fetched from a pinned commit and
  sha256-checked, never committed here.

## Picking up on the Mac (handoff to Claude Code)

The checkout lives at `~/src/ventoy-updater`. Identity is already configured
repo-locally (Marcus1571 + noreply email). The global gitleaks hook prints a
harmless "git-lfs was not found" warning on checkout — ignore it.

Start every build loop with:

```bash
swift build -c release        # compiler output is the fix list
```

Then `./Scripts/make-bundle.sh` for `build/Ventoy Updater.app`, and hand-test only
what needs a human: a real Ventoy stick (scan → check → download → Replace/Keep both).
`.build/` is gitignored; never commit build outputs.

State of the compile: see `STATUS.md` — it records exactly which errors have been
seen and fixed and whether a clean build has been achieved yet.

## Working rules

- **This repo is authored headless; the Mac compiles it.** Never claim compiled or
  behavior-verified state without a Mac run. The operator's first step after a change is
  `swift build -c release`; compiler flags are the fix list.
- **No OS-version or arch branching.** One code path, runtime probing (see
  `macos-native-tools` skill).
- Catalog changes: verify the endpoint is live and the regex matches real hrefs before
  committing. The three `check.kind` implementations are fixed; adding a distro is data
  only. If a source needs a new kind, add it in `UpdateChecker.swift` and document it in
  `KB.md` in the same change.
- Every rule in `Catalog.json` carries a comment-equivalent: the endpoint must have been
  verified live. Keep that claim in `findings.md` when you re-verify.
- Parse-only rules (e.g. Windows 7/8, no official ISO download) have `"check": null` and the
  GUI shows "no update source" — that is a designed state, not a bug.
- Destructive action surface: `Downloader.replace` deletes the old ISO only *after* the
  new file is downloaded and verified on the volume. Do not weaken that ordering.
- Version bumps follow the release sequence in `GOVERNANCE.md`; tag + GitHub Release are
  required for every code change.
