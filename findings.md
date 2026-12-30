# findings

## 2026-12-30 — v1.7.0: self-update verified end to end

The operator clicked Check for Updates in 1.5.0 after the 1.6.0 release and was told
"Everything is up to date": the item only checked the stick, and the app had no updater.
Sparkle ported from diskled-plus. Test: a Developer ID build stamped 1.6.9 in a temp folder →
Check for Updates… → "1.7.0 is now available" → Install Update → relaunched as 1.7.0
(build 10700), notarized; a second check says "You're up to date". The weekly automatic
check was not waited for.

## 2026-12-30 — v1.6.0: Download to… (save to a folder)

- Live saves, compared byte for byte with the stick's copies: Omarchy-Mac-Installer-2.4.2.dmg
  (CLI) and TryOmarchy.exe (GUI into ~/Downloads, published sha256 checked). Existing file, missing
  folder and too little space are refused; nothing is left behind after a failure.
- The stick path was refactored (shared `fetch`), and nothing on the stick had an update,
  so keep both / replace / same-name replace / bad hash were run by a throwaway test
  against a temp folder posing as the volume: all passed. Not re-run on the real stick.
- Audit of all 29 rows (file on the stick vs the file the button would fetch) found two
  wrong matches, invisible while a row only says "up to date": plain Bodhi → AppPack,
  Win10 x32 → x64. Both fixed; partial downloads confirm `bodhi-7.0.0-64.iso` and
  Microsoft's `Win10_22H2_English_x32v1.iso` (4.31 GB, `CD001` at 0x8001). Win10 names
  differ from the stick's only by Microsoft's `v1` suffix.
- "Download LTS to…" was not seen live: no row had an LTS offer that day.
- Two copies of the app running: System Events' `first process whose unix id is N`
  answered for the other copy (same bundle id). `AXUIElementCreateApplication(pid)` hits
  the right one.

## 2026-12-04 — githubReleases kind: TryOmarchy (Mac) and (Windows) now check

The TryOmarchy files are published on GitHub as `releases/latest/download/…` —
a moving URL with no version in the name (which is why the Mac *installer* was
checkable but these weren't: its link carries the version). But the GitHub API
publishes everything needed: `tag_name` (v0.16.0 for try-omarchy-windows),
asset `size`, and the asset's `digest` ("sha256:…").

New source kind `githubReleases` (sixth kind, documented in KB): url =
`api.github.com/repos/<o>/<r>/releases/latest`, candidate = the asset matching
isoPattern, version from the tag, size + sha256 from the asset. For version-less
files the comparison is exact: the stick's file is hashed (1 MiB chunks,
CryptoKit) and compared with the published digest — same → up to date,
different → update available. Without a digest, the published size stands in;
with neither, the check refuses to guess.

Verified live: both stick files hash to exactly the current releases'
digests — `TryOmarchy (Mac)` and `TryOmarchy (Windows)` report "up to date"
(the exe is v0.16.0, published 2026-12-03). A modified file would flip to
"update: v0.16.0 · 11,6 MB" immediately. Repos: `omacom/try-omarchy` (.dmg),
`omacom/try-omarchy-windows` (.exe). Unauthenticated API: 60 req/hour per IP,
two per check — fine for personal use.

## 2026-12-04 — plain files: tagged, parsed, and — where the source really ships them — checked

Follow-up to the plain-file listing: the "file" marker is now a teal tag in the
row's tag group (left side, like arch/variant), and every file is parsed —
`tails-amd64-7.10.img` becomes "Tails v7.10 amd64". Non-ISO files are
update-checked only when their matched rule opts the file extension in via the
new `plainFileExts` field (otherwise a PDF matching "ubuntu" would be offered an
Ubuntu ISO). Enabled pairs, both verified live:

- **tails + `.img`** — Tails' latest.json carries an `img` installation path
  alongside the iso one (verified: 7.18 img + iso); `checkTails` now picks the
  path matching the file's extension. Live check: `tails-amd64-7.10.img` →
  UPDATE available v7.18.
- **omarchy-mac-installer + `.dmg`** — omarchy.org links
  `https://mac.omarchy.org/v1/installer/2.3.18/Omarchy-Mac-Installer-2.3.18.dmg`
  (versioned path and file name); new rule before the generic omarchy rule.
  Live check: installer 2.3.18 → up to date.

Still plain "file" rows, deliberately: `TryOmarchy.exe` (linked only as
`releases/latest/download/TryOmarchy.exe` — no version anywhere to compare) and
`ubuntu_cli_cheat_sheet_2025.pdf` (no source).

Incidental live validation: the operator deleted the old `tails-amd64-7.10.img`
through the app's Delete button right after the img row showed its update offer —
the guarded delete + rescan worked end to end on a non-ISO file.

## 2026-12-06 — v1.5.0: version display + same-name updates

Operator findings after updating the two Omarchy 4.6 ISOs (both worked): (1) the
TryOmarchy rows showed no version — the matched release's version is now shown
next to the name for version-less files once the digest agrees (upToDate carries
the candidate); (2) downloading the newer TryOmarchy.exe failed with "already
exists on the volume" — the early-refusal guard assumed ISO updates always
change the file name. Same-name updates now download to the temp file and go to
a Replace-only confirmation (GUI) or require --replace (CLI). Verified end to
end: TryOmarchy.exe updated 0.16.0 → 0.17.0 through that path, then "up to date
(release v0.17.0)"; the Mac TryOmarchy matches its release v1.5.0.

## 2026-12-04 — plain files listed alongside ISOs

The stick also holds `tails-amd64-7.10.img`, `.dmg`/`.exe` installers, a torrent
and a PDF. Those are now listed as plain "file" rows (size + Delete, no update
checks): `VentoyDisk.otherFiles(in:)` collects every top-level non-hidden
non-ISO file, `allFiles(in:)` merges both lists alphabetically, and
`deleteFile(at:)` replaces the delete guard's ISO-only restriction (still
guarded: fresh listing on a freshly discovered volume; hidden and dotfiles can
never be listed, so never deleted). Live: 32 files listed; a bogus `.dmg` on the
volume and a Mac-side path are both refused.

## 2026-12-04 — five new distros + Omarchy aarch64 (live-verified) and alphabetical sorting

| Rule | Source | Verified live result |
|---|---|---|
| bodhi | SourceForge RSS, project feed without `?path=` | 7.0.0 → `bodhi-7.0.0-64.iso` (1,290,584,064 B), variants hwe/s76/apppack; rc/beta/legacy/torrent files excluded by the isoPattern |
| linuxlite | SourceForge RSS, project feed without `?path=` | 8.2 → `linux-lite-8.2-64bit.iso` (2,564,407,296 B); rc files excluded by the pattern (`8.2-rc1-64bit` breaks the `[0-9.]+-64bit` anchor) |
| qubes | `mirrors.edge.kernel.org/qubes/iso/` flat listing | 4.3.2 → `Qubes-R4.3.2-x86_64.iso` (8 GB); rc files don't match the pattern |
| zorin | `mirrors.edge.kernel.org/zorinos-isos/` two-stage (`18/`) | 18.1 → `Zorin-OS-18.1-Core-64-bit.iso`; Core/Lite/Education variants; Beta and `-r1..r3` re-spins excluded by the pattern |
| bookwormpup | `distro.ibiblio.org/puppylinux/puppy-bookwormpup/BookwormPup64/` two-stage | 10.0.12 → `BookwormPup64_10.0.12.iso` (791 MB); version dirs 10.0.8–10.0.12 |
| omarchy (aarch64) | omarchy.org links BOTH x86 and aarch64 ISOs ("x86 PCs" / "ARM PCs" cards) | 4.5.0 → `omarchy-4.5.0-aarch64.iso`; `notMatch` removed, pattern extended, archFilter on |

Bugs found and fixed by that sweep before they could ship:
1. `UpdateChecker.archFilterTokens` was narrower than the parser's arch
   normalization: `linux-lite-8.2-64bit.iso` candidates (token `64bit`) were
   filtered out of x86_64 checks, and Omarchy candidates (`-x86` → i386) out of
   i386 checks — both "no matching release" despite live candidates. The token
   table now mirrors `ISOParser.archMap` (x86_64: amd64/x86_64/x64/x64v1-3/64bit;
   i386: i386/i686/x86/32bit). Re-check after the fix: verdicts for all 26 stick
   ISOs, none "unrecognized" or "no matching release".
2. Bodhi/Zorin variants (`hwe`, `core`, `lite`, …) are not in the generic variant
   regex — both rules carry an explicit `variantPattern`, so a Core ISO is never
   offered an Education update (equality, not token, matching).
3. Sorting: `isoFiles` is now alphabetical by file name (case-insensitive);
   previously newest-mtime last, so rows jumped around on every scan.

## 2026-12-03 — About-window crash in 1.0.1 (fixed in 1.0.2)

Operator crash report: opening About a second time (after closing it once) crashed
with EXC_BAD_ACCESS / possible pointer-authentication failure inside
`objc_msgSend(makeKeyAndOrderFront:)` from `AppDelegate.showAbout()`.

Cause: AppKit's `NSWindow.isReleasedWhenClosed` defaults to **true** — closing a
window makes AppKit release it, on top of ARC's strong reference in
`aboutWindow`. The stored optional then pointed at freed memory. The main window
had the same latent bug (never triggered: the app has no reopen path yet).

Fix: `isReleasedWhenClosed = false` on both windows. Verified live: open About →
close → open again → window shows, process alive. Lesson: every NSWindow held by
a Swift property in a hand-built (no-nib) app needs this flag set explicitly.

## 2026-12-03 — v1.0.0 notarization (first distribution DMG)

`Scripts/make-dmg.sh` (copied from dotbar's pipeline, shared `diskledplus-notary`
profile) produced `build/dist/VentoyUpdater-1.0.0.dmg`:

- **First submit: Invalid.** Reason (via `notarytool log`): the nested
  `ventoy-updater-cli` binary in `Contents/MacOS/` was unsigned — no Developer ID
  signature, no timestamp, no hardened runtime. The bundle carries TWO executables
  (GUI + CLI), unlike the sibling apps; the app-level signature covers neither.
- **Fix:** `make-bundle.sh` signs the nested CLI first (Developer ID, hardened
  runtime, timestamp), then the bundle. Second submit: **Accepted**, stapled,
  validated. `spctl -a -vv` on the staged app: `source=Notarized Developer ID`.
- Second lesson the same day: a broken fallback in `make-bundle.sh` ran
  `codesign --force "$APP"` without `--sign` when `SIGN_IDENTITY` was unset
  (unquoted `$IDENTITY_ARGS` word-split the identity). Both fixed in 1.0.1.

## 2026-12-03 — catalog source verification (live, from the authoring session)

Every rule in `Catalog.json` was checked against the real endpoint and the exact regex
selection logic was simulated (Python mirror of `UpdateChecker`) before committing:

| Rule | Source | Verified result |
|---|---|---|
| ubuntu | releases.ubuntu.com listing, LTS filter (even year, .04) | 26.04.1 → `ubuntu-26.04.1-desktop-amd64.iso` |
| debian | cdimage.debian.org `/current/{arch}/iso-cd/` listing | 13.8.0 → `debian-13.8.0-amd64-netinst.iso` |
| fedora | getfedora.org/releases.json | 45 → `Fedora-Workstation-Live-45-1.4.x86_64.iso` |
| arch | geo.mirror.pkgbuild.com `/iso/latest/` | 2026.12.01 → `archlinux-2026.12.01-x86_64.iso` |
| tails | tails.net `latest.json` | 7.18, size 1,894,356,992, sha256 present |
| alpine | dl-cdn.alpinelinux.org `latest-stable/releases/{arch}/` | 3.24.4 (rc variants excluded by pattern) |
| kali | cdimage.kali.org `/current/` | 2026.3, amd64 and arm64 both selected by archFilter |
| mint | mirrors.edge.kernel.org/linuxmint/stable/ (two-stage) | 22.3 → `linuxmint-22.3-cinnamon-64bit.iso` |

Bugs found and fixed by that sweep before they could ship:
1. Stage-1 version-dir regex must match the raw href (`24.04.3/`), not a slash-trimmed
   copy — the catalog patterns anchor on the trailing `/`.
2. Tails' `version` lives inside `installations[0]`, not at the JSON root.
3. Kali's iso pattern needed `[a-z0-9-]+` — `[a-z-]+` cannot cross the digits in
   "amd64" and matched nothing.
4. The heanet.ie Linux Mint mirror is dead ("stopped operations"); kernel.org mirror
   used instead.

## 2026-12-03 — parsing decisions

- Arch normalization: amd64/x64/x64v2/x86_64/x86-64 → `x86_64`; arm64/aarch64 →
  `aarch64`; i386/i686/x86 → `i386`. Mint's "64bit" → `x86_64` since 0.2.0 (was left empty).
- Fedora version needs its own pattern: file names carry `40-1.14` (release-compose);
  the generic pattern would report `1.14`.
- Ubuntu's LTS filter is (even year AND minor == 04): excludes the .10 Octobers *and*
  odd-year April interims like 23.04/25.04, includes future 26.04.
- Ubuntu flavors (kubuntu/lubuntu/xubuntu/edubuntu/ubuntu-mate/…) are excluded by
  `notMatch` — the ubuntu checker would serve the GNOME desktop ISO to a flavor user.
- Windows ISOs: no official direct-download source; rule is parse-only (`check: null`).

## 2026-12-03 — first run against a real Ventoy stick (Mac, macOS 27.2)

Stick: 494 GB, MBR Ventoy install, exFAT data partition `Ventoy` (fskit driver),
18 ISOs. Verdicts:

- **Discovery** — failed three ways (wrong plist key, unnamed MBR VTOYEFI partition,
  0 free bytes from the "important usage" capacity key on fskit exFAT). Fixed in 0.2.0;
  `diskutil list -plist` shows the marker as `Content = 0xEF`, `Size = 33554432`, no name.
- **AppleDouble** — the volume holds a `._name.iso` (4 KB) next to every ISO; they
  must never be listed or offered for update.
- **Variant mismatch** — live check offered `ubuntu-26.04.1-desktop-amd64.iso` for a
  live-server ISO and netinst for Debian DVD-1. Fixed (variant must match).
- **Sources re-verified live after the fix** — Ubuntu 26.04 live-server/desktop amd64 →
  26.04.1 of the same variant; Debian DVD-1 (amd64, arm64) → 13.8.0 DVD-1 from
  `current/{arch}/iso-dvd/`; Debian netinst → 13.8.0; Tails 7.10 → 7.18; Mint 22.3
  editions up to date.
- **Ubuntu arm64** — releases.ubuntu.com carries amd64 only; arm64 lives at
  `cdimage.ubuntu.com/ubuntu/releases/<ver>/release/` (the `/releases/` path
  301-redirects there), plus a `+largemem` server variant. Covered since 0.2.1 via
  `archUrls` + `{dir}`; verified live: live-server and desktop arm64 26.04 → 26.04.1,
  largemem not selected, 26.10/27.04 dirs rejected by the LTS filter.
- **"live-server" is not "non-LTS"** — it is Ubuntu's file-name for the server
  installer on every release (ubuntu.com/download/server offers 26.04.1 LTS and
  26.10 under the same naming).
- **Newest + LTS (0.2.2, operator decision)** — the operator wants the newest release
  offered first and the matching LTS below it in grey. Verified live: all four Ubuntu
  ISOs on the stick (live-server/desktop × amd64/arm64, 26.04) → 26.10 with
  26.04.1 LTS alternative. releases.ubuntu.com has no 27.04/ (404); cdimage has
  `27.04/release/` but empty → the stage-1 walk falls back to 26.10. Beta ISOs in
  26.10/ (`ubuntu-26.10-beta-…`) are rejected by the isoPattern.
- **Ubuntu flavours (0.2.3)** — operator pointed to lubuntu.me / xubuntu.org /
  kubuntu.org; their ISOs live at `cdimage.ubuntu.com/<flavour>/releases/<ver>/release/`.
  Verified live: kubuntu/xubuntu/lubuntu 26.04 desktop amd64 → 26.10, LTS 26.04.1.
  Xubuntu also ships `minimal` and riscv64 (riscv64 not parsed as an arch yet).
- **MX Linux (0.2.3)** — mxlinux.org/download-links answers 403 to automated fetches.
  Plain mirror listings probed (kernel.org, rwth-aachen, princeton, dogado, leaseweb,
  umu, clarkson, berkeley, koddos, fau): 404; evowise and funet answer 200 with
  generic pages, no listing. SourceForge's files page only exposes
  `…/stats/timeline` links. Verdict: SourceForge RSS (`rss?path=/Final`, 25 items,
  current release only, size in `filesize`, md5 only). The `/download` link 302s to a
  mirror; with the app's own URLSession the first bytes are the ISO's MBR (`55aa`),
  not an HTML interstitial. Verified: MX-25.2_Xfce_ahs_x64 → MX-25.3_Xfce_ahs_x64.
- **Omarchy (0.2.3)** — `iso.omarchy.org` is a Cloudflare R2 bucket (no listing); the
  omarchy.org page links `omarchy-<ver>-x86.iso` and `-aarch64.iso` directly (4.5.0,
  6,540,910,592 bytes by HEAD). Older files are `omarchy-<ver>.iso` (no arch, x86).
  The generic parser maps `x86` to i386, so aarch64 omarchy files are excluded rather
  than risk an x86 offer. Verified: omarchy-4.0.0 → omarchy-4.5.0-x86.
- **App icon (0.2.4)** — source: Ventoy repo `ICON/logo_512.png` (ventoy.net only serves
  72 px). First render (round logo, transparent corners) was put by macOS 27 onto a
  grey rounded tile and shrunk ("icon jail", checked via `NSWorkspace.icon(forFile:)`);
  drawing our own rounded-square plate on the icon grid fixed it. The logo belongs to
  the Ventoy project (GPL-3 repo); it is fetched at build time, not stored here.
- **Windows (0.2.5)** — microsoft.com/software-download pages answer a Safari UA:
  windows11 → "Version 26H2", edition 3813; windows10ISO → "Version 22H2", edition
  2618. SKU list for 3813: 38 languages, "English" = 27160. First link request (tags
  only) → `ErrorSettings.SentinelReject`. Fido.ps1 (pbatard, commit of 2026-11-03)
  adds the ov-df step (mdt.js → w + rticks → reply); with it the link request succeeds:
  `Windows11_Client_x64_en-us_26300_9457.iso`, expiry +24 h. Re-verified through the
  app's own code: partial download of Win11 26H2 English x64 onto the stick, ISO 9660
  `CD001` at 0x8001, then cancelled and the temp file removed. Verdicts: Win11 25H2 →
  26H2 offered; Win10 22H2 up to date.
- **Download buttons disabled** — confirmed via the accessibility tree
  (`enabled: false` while idle); RowView didn't observe the model. Fixed, re-checked
  `enabled: true` and by screenshot.
- **End-to-end download** — Debian netinst 13.8.0 (794,820,608 bytes) downloaded onto
  the stick, size verified, Keep both; temp dir removed. ~2.5 MB/s, line-limited (curl
  matched it). The byte-wise loop used ≈11% CPU per MB/s → replaced by a chunk
  delegate at ≈2.5% per MB/s (measured on the Tails 7.18 download).
- **App launch** — crashed (`Bundle.module` assertion, resource bundle not in the .app).
  Fixed; screenshot-checked the window listing all 18 ISOs.
