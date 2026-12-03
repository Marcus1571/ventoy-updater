# STATUS

## Now (v0.2.0 — first working build, tested on a real stick)

Clean `swift build -c release` (macOS 27.2, arm64, no warnings). App bundle launches
and lists the stick; CLI `list` / `check` / `download` verified against a real Ventoy
stick (494 GB, MBR install, exFAT, 18 ISOs). Details and measurements: `findings.md`
("first run against a real Ventoy stick"); every fix: `CHANGELOG.md` 0.2.0.

Verified on the stick:
- Discovery, free space, ISO listing (AppleDouble `._*` skipped).
- Live checks: Ubuntu amd64 live-server/desktop → 26.04.1 same variant; Debian DVD-1
  (amd64, arm64) and netinst → 13.8.0 same variant; Tails → 7.18; Mint up to date.
- Downloads onto the stick, Keep both: Debian netinst 13.8.0 (size-verified) and
  Tails 7.18 (sha256-verified). Both new ISOs are now on the stick next to the old ones.
- Early refusal when the new file already exists on the volume.

Not yet exercised by hand:
- **Replace** on the stick (deletes the old ISO; ordering reviewed and guarded, but not
  run, to leave the operator's files alone). GUI download + Replace/Keep both dialog
  likewise — the GUI was only checked for launch and listing.

## Known limitations / next candidates

- Ubuntu arm64 ISOs: "no matching release at source" — arm64 lives on cdimage.ubuntu.com
  with a different layout (see findings). Needs a per-arch URL plus the extra
  `release/` level.
- Ubuntu flavors (kubuntu/lubuntu/xubuntu), MX Linux, omarchy: no rule ("unrecognized").
- `.img` files (Tails ships one) are not listed; ISOs only.
- After Keep both, the old ISO still shows "update available"; downloading it again is
  refused with "already exists on the volume". A "newer copy already on stick" state
  would be clearer.
- No unit tests; the live `check` against the stick is the regression check today.
- No app icon; ad-hoc signing only; notarization pipeline available but not wired.
- Catalog override file:
  `~/Library/Application Support/ventoy-updater/catalog.json` (full replacement).

## Handoff notes

- Build loop: `swift build -c release`, then `./Scripts/make-bundle.sh`.
- The global gitleaks hook prints a harmless "git-lfs was not found" warning — ignore it.
- `.build/` and `build/` are gitignored; never commit build outputs.
