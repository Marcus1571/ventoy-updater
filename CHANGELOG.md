# CHANGELOG

## 1.7.0 — 2026-12-30

New: the app updates itself. "Check for Updates" only ever checked the images on the
stick, so 1.5.0 said "Everything is up to date" with 1.6.0 released.

Behavior changes:
- `Package.swift`, `Package.resolved` — Sparkle 2 (resolved 2.11.2), as in the sibling apps.
- `Sources/ventoy-updater-app/AppDelegate.swift` — app menu: **Check for Updates…** now
  updates the app; the images check is renamed **Check Images for Updates** (⌘R). The
  updater exists only in the bundled app, not in a bare-binary run.
- `Sources/ventoy-updater-app/AppModel.swift` — footer reads "All images are up to date."
- `Scripts/make-bundle.sh` — embeds and signs Sparkle.framework; `SU*` keys (feed =
  `appcast.xml` on main, the suite's shared EdDSA key, weekly check, automatic install);
  `CFBundleVersion` is now an integer (1.7.0 → 10700), which Sparkle's comparison needs.
- `Scripts/make-appcast.sh` (new), `appcast.xml` (new, generated) — the signed update feed.

No behavior change:
- `README.md`, `KB.md`, `AGENTS.md`, `STATUS.md`, `findings.md` — updated.

## 1.6.0 — 2026-12-30

New: **Download to…** on every row whose source was found, up to date or not, saves
that release to a folder you pick on the Mac or any disk. Two wrong-image fixes.

Behavior changes:
- `Sources/VentoyUpdaterCore/Downloader.swift` — new `save(candidate:to:progress:)`:
  same streaming and size + sha256 verification as the stick path (now the shared
  private `fetch`), free-space check on the chosen disk, refuses to overwrite, sets the
  quarantine flag like a browser so Gatekeeper still vets a `.dmg`. The hidden
  `.ventoy-updater-tmp/` folder is now removed after a failed download too (it stayed
  behind, empty). Error texts no longer say "on the volume".
- `Sources/ventoy-updater-app/AppView.swift`, `AppModel.swift` — the "Download to…"
  button after Delete… (and "Download LTS to…" next to an LTS offer); the folder dialog
  names the file, version and size.
- `Sources/ventoy-updater-cli/main.swift` — `download <index> --to <folder>`.
- `Sources/VentoyUpdaterCore/UpdateChecker.swift` — fix: a plain edition matched any
  edition when the rule has a `variantPattern`, so `bodhi-7.0.0-64.iso` was matched to
  `…-apppack.iso`. "No variant" is now matched as its own edition.
- `Sources/VentoyUpdaterCore/ISOParser.swift`, `MicrosoftISO.swift`, `UpdateChecker.swift`
  — fix: Microsoft's `x32` was not a known arch token, so a 32-bit Windows 10 ISO was
  offered the 64-bit one. It now reads as i386 and requests the 32-bit link.

No behavior change:
- `Sources/VentoyUpdaterCore/Models.swift` — `UpdateState.newest`, shared by app and CLI.
- `README.md`, `KB.md`, `AGENTS.md`, `STATUS.md`, `findings.md` — updated.

## 1.5.0 — 2026-12-06

Behavior changes: versions shown for version-less files, same-name updates
downloadable, a Check for Updates menu item (⌘R), and an automatic update check
at startup.

- `Sources/VentoyUpdaterCore/Models.swift` — `UpdateState.upToDate` now carries
  the matched release: for version-less files (GitHub "latest" artifacts) that
  is the only place the stick file's version is known.
- `Sources/ventoy-updater-app/AppView.swift` — a row whose name parses no
  version shows the matched release's version next to the name once the check's
  digest agrees ("TryOmarchy (Mac) v1.5.0"), exactly like ISO rows.
- `Sources/VentoyUpdaterCore/Downloader.swift` — `download` gains `updating:`:
  a same-name update (TryOmarchy.exe → a newer TryOmarchy.exe, which the old
  guard refused with "already exists on the volume") downloads to the temp file
  and proceeds to the Replace step.
- `Sources/ventoy-updater-app/AppModel.swift` — same-name updates ask a
  Replace/Cancel confirmation (keep-both is impossible with one file name);
  cancel removes the temp file and changes nothing.
- `Sources/ventoy-updater-cli/main.swift` — same-name updates require
  `--replace` (clear message otherwise); up-to-date lines show the matched
  release for version-less rows; labelled `progress:` closure.
- `Sources/ventoy-updater-app/AppDelegate.swift` — app menu gains **Check for
  Updates** (⌘R) next to Show/Quit, and startup now runs the update check
  right after the initial scan.
- `findings.md`, `KB.md`, `STATUS.md` — verified live: the Windows TryOmarchy
  updated 0.16.0 → 0.17.0 through the same-name path and then reports
  "up to date (release v0.17.0)"; the Mac one matches its release v1.5.0.

## 1.4.0 — 2026-12-04

Behavior change: the two TryOmarchy files join the update control via a new
GitHub-releases source kind.

- `Sources/VentoyUpdaterCore/DistroCatalog.swift` — new check kind
  `githubReleases` (the sixth; documented in KB).
- `Sources/VentoyUpdaterCore/UpdateChecker.swift` — `checkGitHub` reads
  `releases/latest` (version from `tag_name`, asset by `isoPattern`, size and
  `digest` from the asset). For version-less files, `state()` compares exactly:
  the stick's file is hashed with CryptoKit (1 MiB chunks) against the
  published sha256 — same digest → up to date, different → update available;
  without a digest the published size stands in; with neither, refuse to guess.
- `Sources/VentoyUpdaterCore/Resources/Catalog.json` — new rules
  `try-omarchy-mac` (`omacom/try-omarchy`, `.dmg`) and `try-omarchy-windows`
  (`omacom/try-omarchy-windows`, `.exe`), `plainFileExts` opted in; placed
  before the generic omarchy rule so its "omarchy" substring match can't claim
  them.
- `Sources/ventoy-updater-cli/main.swift` — version-less rows print without a
  dangling "v" (new `versionLabel` helper).
- `findings.md`, `KB.md` — kind + rules documented; verified live (both stick
  files match the current releases' digests — the exe is v0.16.0).

## 1.3.0 — 2026-12-04

Behavior changes: the "file" marker moves into the row's tag group, files are
parsed (names/versions/archs show for them), and two file types join the update
control: Tails' `.img` images and Omarchy's Mac installer `.dmg`.

- `Sources/VentoyUpdaterCore/DistroCatalog.swift` — new optional rule field
  `plainFileExts`: the extensions of non-ISO files a rule may update-check. A
  non-ISO file whose rule doesn't opt its extension in is parsed for display but
  never checked (no Ubuntu ISO offer for a PDF whose name happens to contain
  "ubuntu"). `DistroRule.checks(plainFileNamed:)` is the test.
- `Sources/VentoyUpdaterCore/UpdateChecker.swift` — `checkTails` picks the
  latest.json installation path matching the file's extension (iso or img; both
  verified live, 7.18 each).
- `Sources/VentoyUpdaterCore/Resources/Catalog.json` — `tails` gains
  `"plainFileExts": ["img"]`; new rule `omarchy-mac-installer` (before the
  generic omarchy rule) checks `Omarchy-Mac-Installer-<v>.dmg` linked from
  omarchy.org, `"plainFileExts": ["dmg"]`.
- `Sources/ventoy-updater-app/AppModel.swift` / `AppView.swift` — every file is
  parsed; checkable plain files go through the normal check states; plain rows
  carry a teal "file" tag in the tag group instead of trailing state text.
- `Sources/ventoy-updater-cli/main.swift` — same classification: checkable plain
  files are checked, others print "file — no update checks".
- `findings.md` — live verification (Tails img 7.18; installer 2.3.18; exe has
  no version to compare, PDF has no source — both stay plain).

## 1.2.0 — 2026-12-04

Behavior change: non-ISO files on the stick (.img, .dmg, .exe, .torrent, .pdf, …)
are listed, deletable, and marked "file" — never update-checked.

- `Sources/VentoyUpdaterCore/VentoyDisk.swift` — new `otherFiles(in:)` (top-level
  non-hidden non-ISO files, alphabetical) and `allFiles(in:)` (both lists merged,
  with an `isISO` flag); the listing helper is shared. `deleteFile(at:)` generalizes
  the guarded delete to any listed top-level file; `deleteISO` stays as the
  ISO-specific wrapper. Hidden files (dot-prefixed) can never be listed, so they
  can never be deleted.
- `Sources/VentoyUpdaterCore/Models.swift` — new `UpdateState.plainFile`; a public
  `ParsedISO` init plus `ParsedISO.plainFile(url:sizeBytes:)` for file rows.
- `Sources/ventoy-updater-app/AppModel.swift` / `AppView.swift` — rows are built
  from `allFiles`; plain rows show "file" in the state column and are skipped by
  the update check; the Delete button and its confirmation dialog work for them.
- `Sources/ventoy-updater-cli/main.swift` — `list` shows plain files as
  `[i] <name> | file | <size>`, `check` reports them as "file — no update
  checks", `download` refuses them, `delete` uses `deleteFile` (so it can remove
  any listed file, still requiring `--yes`).
- `findings.md`, `KB.md` — verified live (32 files on the stick; guard refusals
  confirmed).

## 1.1.0 — 2026-12-04

Behavior changes: the ISO list is alphabetical, and five more distros get update
checks plus Omarchy's aarch64 ISOs stop being excluded.

- `Sources/VentoyUpdaterCore/VentoyDisk.swift` — `isoFiles(in:)` sorts
  alphabetically by file name (case-insensitive) instead of newest-mtime last,
  so GUI rows and CLI indices are stable and scannable.
- `Sources/VentoyUpdaterCore/UpdateChecker.swift` — `archFilterTokens` now mirrors
  `ISOParser.archMap`'s normalization sets: `64bit` (and x64v1–v3) added to the
  x86_64 tokens, `x86`/`32bit` to the i386 tokens. Without this, Linux Lite and
  Omarchy x86 candidates were wrongly filtered out ("no matching release").
- `Sources/VentoyUpdaterCore/Resources/Catalog.json` — new rules: `bodhi`
  (SourceForge RSS; hwe/s76/apppack variants via `variantPattern`), `linuxlite`
  (SourceForge RSS), `qubes` (kernel.org mirror flat listing), `zorin`
  (kernel.org `zorinos-isos/` two-stage; core/lite/education variants via
  `variantPattern`), `bookwormpup` (ibiblio two-stage listing). `omarchy`:
  `notMatch` removed and the isoPattern extended — omarchy.org links both the x86
  and the aarch64 ISO, and the arch filter keeps them apart.
- `findings.md` — every source verified live 2026-12-04; full CLI `check` against
  the real stick: 26/26 ISOs with a verdict.
- `KB.md` — supported-distro list and feature map updated.

## 1.0.5 — 2026-12-03

Behavior change: closing the main window no longer strands the app without it.

- `Sources/ventoy-updater-app/AppDelegate.swift` — `applicationShouldHandleReopen`
  shows the main window when a dock click (or `open` on a running instance) finds
  no visible window, and a new app-menu item **Show Ventoy Updater** (⌘1) does the
  same from the menu. Previously, closing the window left the app running with no
  way back except quitting — the dock icon click appeared to do nothing.
- `STATUS.md` — verified live: close window → reopen event and menu item each
  restore it.

## 1.0.4 — 2026-12-03

Behavior change: About page layout — wider and much shorter, no more tall narrow
window clashing with smaller screens.

- `Sources/ventoy-updater-app/AboutView.swift` — 440 pt wide (was 300): the PayPal
  QR now sits beside the tier buttons inside the Support card, and the Report a
  Bug and License & code cards share a row. Height drops from ~1250 to ~570 pt.
- `Sources/ventoy-updater-app/AppDelegate.swift` — About window content rect
  440×620, miniaturizable.
- `STATUS.md` — layout verified by screenshot.

## 1.0.3 — 2026-12-03

Behavior change: legal disclaimer (README + About page), and all links to Ventoy
derefered via href.li so no referrer is sent to ventoy.net.

- `README.md` — an "Unofficial, independent project" blockquote right under the
  title: no affiliation with, association with, authorization, endorsement of, or
  connection to the Ventoy project or its maintainers; the name used only to
  describe purpose; trademarks belong to their respective owners; none of
  Ventoy's software is included or modified; the official site is where to get
  Ventoy; no warranty per the MIT LICENSE. The intro link now goes through
  `https://href.li/?https://www.ventoy.net/`.
- `Sources/ventoy-updater-app/AboutView.swift` — same disclaimer condensed below
  the tagline, with a derefered ventoy.net link ("Want the original? download it
  from its own site").
- `KB.md` — About page documented with the disclaimer.

## 1.0.2 — 2026-12-03

Behavior change: crash fix — the About window could be opened only once per launch.

- `Sources/ventoy-updater-app/AppDelegate.swift` — set `isReleasedWhenClosed = false`
  on both the main and the About window. AppKit windows default to releasing
  themselves when closed; with ARC also owning them, closing the About window
  over-released it and the second "About" click sent `makeKeyAndOrderFront:` to
  freed memory (EXC_BAD_ACCESS in `objc_msgSend`, crash report verified against
  the released 1.0.1 build). Windows now survive close/reopen for the app's
  lifetime.
- `findings.md` — crash record.

## 1.0.1 — 2026-12-03

Behavior change: none (build-script fixes needed to make the 1.0.0 DMG notarizable;
the shipped DMG was rebuilt from this state as VentoyUpdater-1.0.1.dmg).

- `Scripts/make-bundle.sh` — sign the nested `ventoy-updater-cli` executable before
  the bundle when a Developer ID identity is in use: without it Apple rejects the
  notarization ("binary is not signed with a valid Developer ID certificate", no
  timestamp, no hardened runtime — the bundle carries two executables, and the
  app-level signature does not cover the second one). Also fixed the ad-hoc
  fallback, which ran codesign without `--sign`, and replaced an unquoted
  word-splitting-prone `$IDENTITY_ARGS` with a flag.
- `findings.md` — notarization run documented (first Invalid, then Accepted).

## 1.0.0 — 2026-12-03

Behavior change: first public distribution — Developer ID signed, notarized DMG,
About page with the standard support cards, app menu.

- `Scripts/make-dmg.sh` — new: the distribution pipeline (same as dotbar/usagebar/
  diskled-plus): rebuilds the bundle with the Developer ID identity (hardened
  runtime + timestamp), stages app + /Applications symlink, `hdiutil create`
  UDZO, signs the DMG container, submits to Apple via the shared
  `diskledplus-notary` keychain profile, staples and validates.
- `Scripts/make-bundle.sh` — `SIGN_IDENTITY` support (Developer ID → hardened
  runtime + timestamp; ad-hoc otherwise, also fixing a broken fallback that ran
  codesign without `--sign`); copies `assets/paypal-qr.png` into Resources;
  `NSHumanReadableCopyright` (© Marcus1571); `VERSION` override.
- `Sources/ventoy-updater-app/AboutView.swift` — new: the About mini page (sibling
  standard): icon header, Support card (PayPal.me QR + €1/€5/€10 tier buttons +
  link), Report a Bug, License & code, tagline.
- `Sources/ventoy-updater-app/AppDelegate.swift` — a real app menu (About ⌘,
  Quit ⌘Q) and the About window it opens.
- `Scripts/make-qr.swift`, `assets/paypal-qr.png` — new: self-verifying PayPal QR
  generator and the committed asset (468×468, decodes to the PayPal.me link).
- `README.md` — Install section (DMG from Releases) alongside Build from source.
- `AGENTS.md`, `KB.md` — pipeline and About documented.

## 0.3.1 — 2026-12-03

Behavior change: row layout — size shown up front, Delete moved into the row start,
update label carries the new ISO's size.

- `Sources/ventoy-updater-app/AppView.swift` — the row's tag group now ends with a
  grey size tag (`humanSize` of the ISO on the stick), and the "Delete…" button
  follows it immediately; the trailing stack keeps only state + Download buttons.
  The orange update label appends the candidate's published size when the source
  publishes one ("update: v26.10 · 2,9 GB"; omitted when unknown).
- `STATUS.md` — verified with a live re-check against the stick.

## 0.3.0 — 2026-12-03

Behavior change: an ISO on the stick can be deleted outright (GUI button, CLI command).

- `Sources/VentoyUpdaterCore/VentoyDisk.swift` — new `deleteISO(at:)` plus
  `DeleteError`: refuses anything that is not a top-level `.iso` in a fresh
  `isoFiles` listing on a freshly `discover()`-ed Ventoy volume, removes the file,
  then best-effort removes the AppleDouble `._<name>` sidecar exFAT leaves behind.
- `Sources/ventoy-updater-app/AppModel.swift` — `delete(_:)` shows a destructive
  NSAlert confirmation first (Delete/Cancel, warning style), then deletes and rescans;
  failure surfaces in the status line.
- `Sources/ventoy-updater-app/AppView.swift` — per-row "Delete…" button (small,
  disabled while busy), left of the state text.
- `Sources/ventoy-updater-cli/main.swift` — new `delete <index> [--yes]`: without
  `--yes` it prints what would be deleted and exits 0; with it, deletes via the same
  guarded core function. Usage text updated.
- `AGENTS.md`, `KB.md`, `README.md` — delete documented (feature map row, CLI usage,
  pitch sentence).

## 0.2.5 — 2026-12-03

Behavior change: Windows 10 and 11 ISOs are checked and downloaded from Microsoft.

- `Sources/VentoyUpdaterCore/MicrosoftISO.swift` — new: `check` reads the public
  download page (version + edition id, one GET); `link(for:)` runs the Fido-style
  handshake (vlscppe tags, ov-df mdt.js + reply), picks the language SKU from the file
  name, returns the signed ~24 h link. `MicrosoftError` explains a Sentinel reject.
- `Sources/VentoyUpdaterCore/Models.swift` — `UpdateCandidate.microsoft` (internal):
  defers the guarded link request to download time.
- `Sources/VentoyUpdaterCore/Downloader.swift` — resolves that link (and its size via
  HEAD) before the free-space check and the transfer.
- `Sources/VentoyUpdaterCore/DistroCatalog.swift`, `UpdateChecker.swift` — new kind
  `microsoftIso`.
- `Sources/VentoyUpdaterCore/Resources/Catalog.json` — `windows11` (x64 page; arm64 page
  via `archUrls`) and `windows10` rules ahead of the parse-only `windows` fallback.
- `README.md`, `KB.md`, `AGENTS.md` — Windows documented.

## 0.2.4 — 2026-12-03

Behavior change: the app has an icon.

- `Scripts/make-icon.swift` — new: renders the iconset at every size. Ventoy's own logo
  on a light rounded-square plate (Apple icon grid, 824 px at 1024) with a green
  download badge (arrow over a tray) at the bottom right. The plate is required: on
  macOS 26+ a non-squircle icon is shrunk onto a grey tile by the system.
- `Scripts/make-bundle.sh` — fetches `ICON/logo_512.png` from Ventoy's repo at pinned
  commit `db894fd`, checks its sha256, runs make-icon.swift + `iconutil` into
  `Contents/Resources/AppIcon.icns`, sets `CFBundleIconFile`. No network or hash
  mismatch → warning, bundle built without an icon. The logo is cached in `build/`.
- `AGENTS.md` — layout lists make-icon.swift.

## 0.2.3 — 2026-12-03

Behavior changes: five more distros get update checks (the operator supplied the
download pages); every ISO on the test stick now has a source.

- `Sources/VentoyUpdaterCore/Resources/Catalog.json` — new rules: `kubuntu`, `xubuntu`,
  `lubuntu` (cdimage.ubuntu.com, same `{dir}release/` layout, LTS track → LTS
  alternative), `mx` (sourceforgeRss), `omarchy` (listing over omarchy.org's links,
  x86 only; aarch64 files excluded via `notMatch`).
- `Sources/VentoyUpdaterCore/DistroCatalog.swift` — new kind `sourceforgeRss`.
- `Sources/VentoyUpdaterCore/UpdateChecker.swift`:
  - `checkSourceForge`: reads `<media:content url filesize>` from a SourceForge RSS feed.
  - Stage 2 refactored into `pick(_:…)`, shared by listing and sourceforgeRss; candidates
    are (file name, URL, size) entries. `isoPattern` now matches the *file name*, so
    absolute links (omarchy.org → iso.omarchy.org) work; existing patterns already
    targeted file names, so no behavior change for them.
  - `variantMatches`: with a rule `variantPattern`, the candidate's variant must be equal,
    not merely contain the token — MX `Xfce` would otherwise match `Xfce_ahs` (a
    different kernel). Rules without a pattern keep token matching.
  - `hrefMatchesArch`: non-alphanumeric token boundaries instead of `-tok-`/`-tok.iso`,
    so `MX-…_x64.iso` matches. Ubuntu's `+largemem` stays excluded by its isoPattern.
- `Sources/VentoyUpdaterCore/Models.swift` — variant label: `_` splits words, `dvd`/
  `ahs`/`kde` uppercased ("MX Linux Xfce AHS").
- `README.md`, `KB.md` — distro list, schema.

## 0.2.2 — 2026-12-03

Behavior changes:
- **Ubuntu offers the newest release, plus the newest LTS as a second choice.** Before,
  the ubuntu rule only ever looked at LTS dirs (26.04 → 26.04.1). Now the main offer
  is the newest release (26.10) and, when that is not the LTS, the matching LTS
  (26.04.1, same edition and arch) is offered below it.
  - `Sources/VentoyUpdaterCore/Models.swift` — `UpdateState.updateAvailable` carries
    `lts: UpdateCandidate?`.
  - `Sources/VentoyUpdaterCore/UpdateChecker.swift` — `latest` ignores the LTS filter;
    new `latestLTS` applies it; new `state(for:rule:)` combines both (LTS kept only when
    it differs from and is newer than the ISO on the stick; an LTS-check failure is
    logged and does not hide the main offer). Stage 1 now tries the 3 newest version
    dirs in turn and takes the first that holds a matching ISO: cdimage.ubuntu.com has
    an empty `27.04/release/` placeholder, which would otherwise yield nothing. A 404 on
    a version dir's sub-path counts as "try the next dir".
  - `Sources/ventoy-updater-app/AppView.swift`, `AppModel.swift` — grey "or LTS: vX"
    line with its own "Download LTS" button; `download(_:_:)` takes the chosen candidate.
  - `Sources/ventoy-updater-cli/main.swift` — `check` prints the LTS line;
    `download <index> --lts` fetches it.
- **Download buttons were stuck disabled.** `RowView` held the model as a plain `let`,
  so rows drawn while a check ran (busy) never re-rendered when it finished. Now
  `@ObservedObject` (`AppView.swift`).

## 0.2.1 — 2026-12-03

Behavior change: Ubuntu arm64 ISOs (live-server and desktop) now get updates. They
showed "no matching release at source" because releases.ubuntu.com carries amd64 only.

- `Sources/VentoyUpdaterCore/DistroCatalog.swift` — new optional `CheckRule.archUrls`
  (parsed arch → alternate base URL, wins over `variantUrls`).
- `Sources/VentoyUpdaterCore/UpdateChecker.swift` — `{arch}`-style `{dir}` placeholder:
  when a base URL contains `{dir}`, stage 1 lists the part before it and stage 2
  substitutes the chosen version dir there (for layouts like
  `…/releases/<ver>/release/`). URLs without `{dir}` behave as before.
- `Sources/VentoyUpdaterCore/Resources/Catalog.json` — ubuntu: `archUrls.aarch64` =
  `https://cdimage.ubuntu.com/ubuntu/releases/{dir}release/`; `isoPattern` accepts
  `amd64|arm64` (`+largemem` server images stay excluded by the pattern and archFilter).

## 0.2.0 — 2026-12-03

First Mac build and first run against a real Ventoy stick (MBR install, exFAT data
partition, 18 ISOs). The 0.1.1 main-actor fixes compiled clean; everything below was
found by running it.

Behavior changes (fixes):
- `Sources/VentoyUpdaterCore/DistroCatalog.swift` — **the app crashed at launch**:
  `Bundle.module` traps when SwiftPM's resource bundle is missing, and `make-bundle.sh`
  never copied it (SwiftPM also expects it at the .app root, where codesign forbids it).
  New `embeddedCatalogURL()`: `Bundle.main` (the .app's `Contents/Resources`) first,
  then the SwiftPM bundle next to the executable (dev builds). New optional
  `CheckRule.variantUrls`.
- `Scripts/make-bundle.sh` — copies `Catalog.json` into `Contents/Resources`.
- `Sources/VentoyUpdaterCore/VentoyDisk.swift` — **no stick was ever found**, three bugs:
  the whole-disk key is `ParentWholeDisk` (was `ParentWholeDiskAsDiskName`, absent);
  an MBR Ventoy install leaves the VTOYEFI partition unnamed (type `0xEF`, 32 MiB, no
  file system macOS mounts), so it now matches by name *or* type + exact 32 MiB size;
  free space read `volumeAvailableCapacityForImportantUsage`, which is 0 on fskit exFAT
  (every download would have failed the space check) — now `volumeAvailableCapacity`.
  ISO listing skips AppleDouble `._*.iso` sidecars macOS writes on exFAT.
- `Sources/VentoyUpdaterCore/UpdateChecker.swift` — **wrong-image updates**: listing
  candidates were filtered by arch only, so a live-server ISO was offered the desktop
  ISO and Debian DVD-1 was offered netinst; Replace would have swapped the image type.
  Candidates must now carry the parsed variant (`hrefMatchesVariant`). `variantUrls`
  picks a per-variant base URL (Debian DVD lives in `iso-dvd/`).
- `Sources/VentoyUpdaterCore/ISOParser.swift` — arch/variant tokens used `\b`, which
  treats `_` as a word char (`Win11_25H2_English_x64`, `MX-25.2_Xfce_ahs_x64` parsed no
  arch/variant); now non-alphanumeric boundaries. Added `64bit`, `32bit`, `x64v1`–`v3`
  arch tokens and the `dvd` variant.
- `Sources/VentoyUpdaterCore/Models.swift` — new `UpdateState.noMatchingRelease`;
  display name renders `dvd` as "DVD".
- `Sources/ventoy-updater-app/AppModel.swift`, `AppView.swift`,
  `Sources/ventoy-updater-cli/main.swift` — "nothing matching at the source" is shown
  as such instead of "up to date".
- `Sources/VentoyUpdaterCore/Downloader.swift` — byte-by-byte `AsyncBytes` loop
  (≈11% CPU per MB/s, would cap near 9 MB/s) replaced by `ChunkSink`, a URLSession
  data delegate that writes + hashes each chunk on the delegate queue (≈2.5% CPU per
  MB/s; blocking writes give backpressure instead of RAM buffering). Non-2xx HTTP now
  fails the download. Progress reported at most once per MiB.
  `download` refuses up front when the new file name already exists on the volume
  (an earlier Keep both), and `replace` checks the destination before removing the
  old ISO — previously a name clash failed the move *after* the old ISO was deleted.

No behavior change:
- `Sources/ventoy-updater-app/AppDelegate.swift` — window title "Ventoy Updater".
- `Sources/ventoy-updater-cli/main.swift` — unused binding warning removed.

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
