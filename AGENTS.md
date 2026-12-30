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
onto the Ventoy volume** (never staged on the Mac's own disk), and finally offers Replace
(old ISO removed, new one in place) or Keep both. "Download to…" saves a release to a
folder the user picks instead.

## Layout

- `Sources/VentoyUpdaterCore/` — Foundation-only domain core, importable by app and CLI.
  - `DistroCatalog.swift` + `Resources/Catalog.json` — the data-driven rules.
  - `UpdateChecker.swift` — five verified source kinds: `listing` (HTML directory
    listing, optional version-dir walk), `fedoraReleases` (releases.json),
    `tailsLatest` (latest.json), `sourceforgeRss` (SourceForge feed), `microsoftIso`
    (implemented in `MicrosoftISO.swift`). `state(for:rule:)` is the one entry point
    app and CLI use (newest release + optional LTS alternative).
  - `MicrosoftISO.swift` — Windows: page-based version check; the guarded signed-link
    handshake runs only at download time.
  - `VentoyDisk.swift` — volume discovery via `diskutil` (a volume is Ventoy when its
    whole disk carries Ventoy's 32 MiB marker partition, named VTOYEFI or MBR type 0xEF),
    plus the guarded `deleteISO(at:)` for removing a listed ISO (with its AppleDouble sidecar).
  - `Downloader.swift` — chunked download into a hidden `.ventoy-updater-tmp/` on the
    volume, size + sha256 verification, `replace` / `keepBoth`; `save` for a user-picked folder.
- `Sources/ventoy-updater-app/` — AppKit/SwiftUI GUI (`main.swift` + AppDelegate +
  AppModel + AppView).
- `Sources/ventoy-updater-cli/` — scriptable companion (`list`, `check`, `download`,
  `delete` requires `--yes`).
- `Scripts/make-bundle.sh` — Mac-side: builds release and assembles `Ventoy Updater.app`
  (ad-hoc signed; `SIGN_IDENTITY="Developer ID …"` gives hardened runtime + timestamp).
- `Scripts/make-icon.swift` — renders the app iconset at build time (called by
  make-bundle.sh); the Ventoy logo it uses is fetched from a pinned commit and
  sha256-checked, never committed here.
- `Scripts/make-dmg.sh` — distribution build: Developer ID signing, DMG, notarization
  and stapling through the shared `diskledplus-notary` keychain profile (same
  pipeline as the other apps).
- `Scripts/make-appcast.sh` — writes `appcast.xml`, the feed the app updates itself from.
  Run and push it after every release, once the DMG is live (`KB.md`, "App updates");
  without it, installed copies never see the release.
- `Scripts/make-qr.swift` — regenerates `assets/paypal-qr.png` (committed,
  self-verifying) for the About page's PayPal donation card.

## Working on the Mac

The checkout lives at `~/src/ventoy-updater`. Identity is configured repo-locally
(Marcus1571 + noreply email); `origin` is the SSH remote
(`git@github.com:Marcus1571/ventoy-updater.git` — the HTTPS remote had no credential
helper). The global gitleaks hook prints a harmless "git-lfs was not found" warning on
checkout — ignore it.

Start every build loop with:

```bash
swift build -c release        # compiler output is the fix list
```

Then `./Scripts/make-bundle.sh` for `build/Ventoy Updater.app`. With a Ventoy stick
mounted, `.build/release/ventoy-updater-cli check` is the live regression check (every
source, real file names). `.build/` and `build/` are gitignored; never commit build
outputs. Current verified state: `STATUS.md`.

## Working rules

- **Never claim compiled or behavior-verified state without a Mac run.** Headless
  sessions (no Swift toolchain) must say so in STATUS; on the Mac, build and run the
  CLI against the stick before claiming a fix.
- **No OS-version or arch branching.** One code path, runtime probing (see
  `macos-native-tools` skill).
- Catalog changes: verify the endpoint is live and the regex matches real hrefs before
  committing. The five `check.kind` implementations are fixed; adding a distro is data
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
