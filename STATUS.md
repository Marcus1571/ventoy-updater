# STATUS

## Now (v1.7.0 — the app updates itself; Download to… saves any listed release to a folder)

1.7.0 adds self-update through Sparkle ("Check for Updates…" in the app menu, plus a
weekly check); the images check is now "Check Images for Updates" (⌘R). Versions up to
1.6.0 cannot update themselves: 1.7.0 has to be installed by hand once.

1.6.0 adds a "Download to…" button to every row whose source was found (CLI:
`download <index> --to <folder>`), and fixes two rows that matched the wrong image
(plain Bodhi → AppPack, Windows 10 x32 → x64). Verified in the app and the CLI:
`findings.md`, 2026-12-30.

Clean `swift build -c release` (macOS 27.2, arm64, no warnings). App bundle launches
and lists the stick; CLI `list` / `check` / `download` verified against a real Ventoy
stick. Details and measurements: `findings.md`; every fix: `CHANGELOG.md`.

New in 0.3.0 — delete an ISO you no longer want (0.3.1 polish: the row shows a size
tag after the variant tag, the Delete… button sits right after it, and the orange
update label carries the new ISO's size). 1.0.0 adds the distribution pipeline:
`Scripts/make-dmg.sh` produces a Developer ID signed, notarized, stapled DMG
(shared `diskledplus-notary` profile), the About mini page (⌘, — PayPal QR,
tier buttons, bug link, MIT/license card) and a proper app menu. 1.0.1 fixed the
distribution signing (nested CLI binary must be signed before the bundle);
1.0.2 fixes an About-window crash on reopen (`isReleasedWhenClosed`); 1.0.3 adds
the non-affiliation disclaimer (README + About) and sends every link to Ventoy
through the href.li dereferer (no referrer leaks to ventoy.net); 1.0.4 makes the
About page a compact 440×570 layout; 1.0.5 makes the main window reachable again
after closing (dock reopen + a Show Ventoy Updater menu item, ⌘1). 1.1.0 sorts
the list alphabetically and adds Bodhi, Linux Lite, Qubes OS, Zorin OS and
BookwormPup (plus Omarchy aarch64). 1.2.0 lists the stick's non-ISO files
(.img/.dmg/.torrent/…) as plain "file" rows that can be deleted but never checked.
1.3.0 turns those rows into parsed rows (name/version/arch shown), moves the
"file" marker into the tag group, and brings two file types into the update
control via the new rule field `plainFileExts`: Tails' `.img` (latest.json has an
img path) and Omarchy's Mac installer `.dmg` (versioned link on omarchy.org).
TryOmarchy.exe (no version to compare) and the PDF (no source) stay plain.
1.4.0 brings even the version-less files under the update control with a sixth
source kind, `githubReleases`: version from the release tag, and the stick's
file hashed against the release's published sha256 — TryOmarchy (Mac) and
(Windows) now check (both currently byte-identical to the latest releases).
1.5.0 shows the matched release's version next to the name for those rows
("TryOmarchy (Windows) v0.17.0"), makes same-name updates downloadable (the
old "already exists on the volume" refusal is gone; the GUI offers Replace,
the CLI requires --replace), adds a Check for Updates menu item (⌘R; images only, renamed in 1.7.0) and
checks all sources automatically at startup.
- GUI: per-row "Delete…" button, guarded by a destructive confirmation dialog, then
  a rescan. CLI: `delete <index>` prints what would go and refuses without `--yes`.
- `VentoyDisk.deleteISO(at:)` is guarded: only a top-level `.iso` that a fresh
  listing on a freshly discovered Ventoy volume shows may be removed; it also
  removes the AppleDouble `._<name>` sidecar exFAT leaves behind.
- Verified live on the stick (2026-12-03): CLI index/out-of-range and refuse-without-
  `--yes` paths; the core guard refused `._stolen.iso` (sidecar), a non-listed name
  on the volume, and an ISO path on the Mac's own disk. A real delete was NOT run
  against the stick by hand — the operator's files stay untouched. The 0.3.1 layout
  (size tag, inline Delete, update label size) was verified with a live check run in
  the rebuilt app and a window screenshot.

The 0.2.x verified state, unchanged:
- Live checks: Ubuntu amd64 + arm64 live-server/desktop → 26.10, with 26.04.1 LTS
  offered below (since 0.2.2); Kubuntu/Xubuntu/Lubuntu → 26.10 + 26.04.1 LTS,
  MX 25.2 Xfce AHS → 25.3 Xfce AHS, Omarchy 4.0.0 → 4.5.0 (since 0.2.3);
  Windows 11 25H2 → 26H2, Windows 10 22H2 up to date (since 0.2.5; link handshake and
  first bytes verified, full Windows download not run); Debian DVD-1
  (amd64, arm64) and netinst → 13.8.0 same variant; Tails → 7.18; Mint up to date.
- Downloads onto the stick, Keep both: Debian netinst 13.8.0 (size-verified) and
  Tails 7.18 (sha256-verified). Both new ISOs are now on the stick next to the old ones.
- Early refusal when the new file already exists at the destination.

Not yet exercised by hand:
- **Replace** on the stick (deletes the old ISO; ordering reviewed and guarded, but not
  run, to leave the operator's files alone), and the same goes for a real deletion —
  the GUI download + Replace/Keep both dialog and the GUI Delete confirmation dialog
  were only checked for launch, listing, the LTS line and enabled buttons.

## Known limitations / next candidates

- Omarchy aarch64 ISOs: excluded (the parser reads Omarchy's `x86` as i386; needs a
  per-rule arch alias). riscv64 is not a known arch token.
- An interrupted download (app killed) leaves its `.part` in `.ventoy-updater-tmp/`
  on the stick; only a re-download of the same file clears it.
- `.img` files (Tails ships one) are not listed; ISOs only.
- After Keep both, the old ISO still shows "update available"; downloading it again is
  refused with "already exists there". A "newer copy already on stick" state
  would be clearer.
- No unit tests; the live `check` against the stick is the regression check today.
- App icon since 0.2.4. Ad-hoc signing only; notarization pipeline (publish-macos-app)
  available but not wired.
- Catalog override file:
  `~/Library/Application Support/ventoy-updater/catalog.json` (full replacement).

## Handoff notes

- Build loop: `swift build -c release`, then `./Scripts/make-bundle.sh`.
- Distribution: `./Scripts/make-dmg.sh` → `build/dist/VentoyUpdater-<version>.dmg`
  (Developer ID signed, notarized, stapled; version from CHANGELOG's top heading).
  Notarization: Accepted 2026-12-03 after signing the nested CLI binary first
  (first submit was Invalid — see `findings.md`); verified `spctl: Notarized
  Developer ID`. Latest DMG ships with the v1.0.1 release.
- The global gitleaks hook prints a harmless "git-lfs was not found" warning — ignore it.
- `.build/` and `build/` are gitignored; never commit build outputs.
