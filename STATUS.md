# STATUS

## Now (v0.2.5 — first working build, tested on a real stick)

Clean `swift build -c release` (macOS 27.2, arm64, no warnings). App bundle launches
and lists the stick; CLI `list` / `check` / `download` verified against a real Ventoy
stick (494 GB, MBR install, exFAT, 18 ISOs). Details and measurements: `findings.md`
("first run against a real Ventoy stick"); every fix: `CHANGELOG.md` 0.2.0.

Verified on the stick:
- Discovery, free space, ISO listing (AppleDouble `._*` skipped).
- Live checks: Ubuntu amd64 + arm64 live-server/desktop → 26.10, with 26.04.1 LTS
  offered below (since 0.2.2); Kubuntu/Xubuntu/Lubuntu → 26.10 + 26.04.1 LTS,
  MX 25.2 Xfce AHS → 25.3 Xfce AHS, Omarchy 4.0.0 → 4.5.0 (since 0.2.3);
  Windows 11 25H2 → 26H2, Windows 10 22H2 up to date (since 0.2.5; link handshake and
  first bytes verified, full Windows download not run); Debian DVD-1
  (amd64, arm64) and netinst → 13.8.0 same variant; Tails → 7.18; Mint up to date.
- Downloads onto the stick, Keep both: Debian netinst 13.8.0 (size-verified) and
  Tails 7.18 (sha256-verified). Both new ISOs are now on the stick next to the old ones.
- Early refusal when the new file already exists on the volume.

Not yet exercised by hand:
- **Replace** on the stick (deletes the old ISO; ordering reviewed and guarded, but not
  run, to leave the operator's files alone). GUI download + Replace/Keep both dialog
  likewise — the GUI was checked for launch, listing, the LTS line and enabled buttons.

## Known limitations / next candidates

- Omarchy aarch64 ISOs: excluded (the parser reads Omarchy's `x86` as i386; needs a
  per-rule arch alias). riscv64 is not a known arch token.
- An interrupted download (app killed) leaves its `.part` in `.ventoy-updater-tmp/`
  on the stick; only a re-download of the same file clears it.
- `.img` files (Tails ships one) are not listed; ISOs only.
- After Keep both, the old ISO still shows "update available"; downloading it again is
  refused with "already exists on the volume". A "newer copy already on stick" state
  would be clearer.
- No unit tests; the live `check` against the stick is the regression check today.
- App icon since 0.2.4. Ad-hoc signing only; notarization pipeline (publish-macos-app)
  available but not wired.
- Catalog override file:
  `~/Library/Application Support/ventoy-updater/catalog.json` (full replacement).

## Handoff notes

- Build loop: `swift build -c release`, then `./Scripts/make-bundle.sh`.
- The global gitleaks hook prints a harmless "git-lfs was not found" warning — ignore it.
- `.build/` and `build/` are gitignored; never commit build outputs.
