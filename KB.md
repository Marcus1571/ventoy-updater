# KB — ventoy-updater

## Feature map

| Capability | Where |
|---|---|
| Find Ventoy volumes | `VentoyDisk.discover()` — volume whose whole disk (`ParentWholeDisk` from `diskutil info -plist`) carries Ventoy's marker partition in `diskutil list -plist`: named `VTOYEFI` (GPT install) or unnamed type `0xEF` of exactly 32 MiB (MBR install; macOS mounts no file system there) |
| List ISOs | `VentoyDisk.isoFiles(in:)` — top-level `*.iso` with sizes, alphabetically by file name (case-insensitive), skipping AppleDouble `._*` sidecars macOS writes on exFAT |
| List other files | `VentoyDisk.otherFiles(in:)` / `.allFiles(in:)` — every other top-level file (.img, .dmg, .torrent, .pdf, …) in the same alphabetical list; tagged "file" in the row, and update-checked only when the matched rule opts the extension in via `plainFileExts` (Tails `.img` via its latest.json img path, Omarchy's Mac installer `.dmg` via omarchy.org) |
| Parse a file name | `ISOParser.parse(fileName:sizeBytes:fileURL:catalog:)` → OS name, version, arch, variant; generic fallback keeps unknown names visible |
| Check for a newer release | `UpdateChecker.state(for:rule:)` → up to date / no matching release / update (+ optional LTS alternative); built on `latest` and `latestLTS` |
| Download onto the stick | `Downloader.download(candidate:volume:progress:)` — streams into `<volume>/.ventoy-updater-tmp/<name>.part` (the folder is removed when done or failed) |
| Download to a folder | `Downloader.save(candidate:to:progress:)` — the newest release (or the LTS offer) into any folder, same verification as the stick path; refuses to overwrite, checks that disk's free space, sets the quarantine flag. GUI "Download to…" shows once the check found a release; rows without a source have no button |
| Finish the update | `Downloader.replace(oldURL:downloadedTemp:)` or `.keepBoth(...)` — old ISO only removed *after* the new one is on the volume and verified |
| Delete a file | `VentoyDisk.deleteFile(at:)` (ISOs via `deleteISO`) — refuses anything that is not a top-level file in a fresh listing on a freshly discovered Ventoy volume; removes the AppleDouble `._<name>` sidecar too. GUI asks first; CLI needs `--yes` |

## Catalog schema (`Sources/VentoyUpdaterCore/Resources/Catalog.json`)

Rule fields: `id`, `name`, `match` (any substring, case-insensitive; first rule wins —
order the array most-specific first), `notMatch` (optional exclusions),
`versionPattern` / `variantPattern` (optional overrides of the generic regexes),
`check` (null = parse-only, GUI shows "no update source").

`check` fields:
- `kind`: `listing` | `fedoraReleases` | `tailsLatest` | `sourceforgeRss` | `microsoftIso` ([Windows](#windows-microsoftiso-microsoftisoswift)) | `githubReleases`
  (`githubReleases`: GitHub's `api.github.com/repos/<o>/<r>/releases/latest` —
  version from `tag_name` with a leading "v" stripped, asset matched by
  `isoPattern`, size and `digest` ("sha256:…") from the asset. Unauthenticated,
  60 requests/hour per IP.)
  (`sourceforgeRss`: a SourceForge project feed, `…/rss?path=/<dir>`; each file comes
  from `<media:content url="…/<file>/download" filesize="N">`, so size is known up front
  and the `/download` link redirects to a mirror)
- `url`: source; `{arch}` is substituted (default tokens: x86_64→amd64, aarch64→arm64,
  i386→i386; override per rule with `archDirTokens`)
- `versionDirPattern`: optional stage-1 walk — regex over hrefs (group 1 = version),
  e.g. `^([0-9]+\.[0-9]+)/$`; the stage-2 URL is `url + <dir href>`. The 3 newest dirs
  are tried in turn; the first holding a matching ISO wins (empty placeholders skipped)
- `versionDirFilter`: `lts` = the rule has an LTS track (even year + minor `.04`,
  Ubuntu). The main offer ignores it (newest release); the LTS candidate uses it and is
  shown as a second, grey offer when it differs from the newest and is newer than the
  ISO on the stick (`UpdateChecker.state`, `UpdateState.updateAvailable(_, lts:)`)
- `isoPattern`: matched against the candidate's *file name* (last path component of a
  relative or absolute href, or of the RSS file URL), e.g. `^kubuntu-([0-9.]+)-…\.iso$`
- `archFilter`: true = only files whose arch token (non-alphanumeric boundaries, so
  `_x64` counts) matches the parsed ISO arch
- `variantUrls`: listing only, optional — parsed variant → alternate base URL (same
  `{arch}` rules), e.g. Debian `dvd` → `…/current/{arch}/iso-dvd/`
- `archUrls`: listing only, optional — parsed arch → alternate base URL (wins over
  `variantUrls`), e.g. Ubuntu `aarch64` → cdimage.ubuntu.com
- `{dir}` in any listing base URL: where the stage-1 version dir is inserted when it is
  not the last segment (`…/releases/{dir}release/`); without it the dir is appended

With a rule `variantPattern`, a candidate's own extracted variant must *equal* the ISO's
(MX `xfce` never matches `Xfce_ahs`; an ISO without a variant matches only candidates
without one, so plain Bodhi never gets `apppack`). Without one, candidates must carry the parsed variant as a token (`live-server` never
gets `desktop`, `dvd` never gets `netinst`). When nothing matches, the row reads
"no matching release at source", not "up to date".
- `variantPreference`: fedoraReleases only, when the disk ISO has no parseable variant

Version comparison is numeric-aware (`1.10` > `1.9`, `2026.12` > `2026.3`). Candidates
with `rc`/`beta`/`alpha`/`test` in the version are never selected.

## Supported distros (v1)

- Ubuntu, Kubuntu, Xubuntu, Lubuntu — newest release + LTS alternative; Ubuntu amd64
  from releases.ubuntu.com, everything else from `cdimage.ubuntu.com/<flavour>/releases/<ver>/release/`
- Debian (netinst, DVD-1), Fedora, Arch Linux, Tails, Alpine, Kali, Linux Mint
- MX Linux — SourceForge RSS `/Final` (Xfce, Xfce AHS, KDE, Fluxbox editions)
- Bodhi Linux — SourceForge RSS, project-wide feed; Standard / HWE / s76 / AppPack variants
- Linux Lite — SourceForge RSS, project-wide feed
- Qubes OS — kernel.org's mirror, flat listing of every release ISO
- Zorin OS — kernel.org's mirror `zorinos-isos/<major>/` (two-stage); Core / Lite / Education variants
- BookwormPup (Puppy Linux) — ibiblio listing, two-stage version dirs
- Omarchy — x86 and aarch64 ISOs plus the Mac installer `.dmg`, all linked from
  omarchy.org (`iso.omarchy.org` / `mac.omarchy.org`)
- TryOmarchy for Mac (`.dmg`) and Windows (`.exe`) — GitHub releases
  (`omacom/try-omarchy`, `omacom/try-omarchy-windows`); version-less files, so
  the stick's file is hashed and compared with the release's published sha256

- Windows 11 (x64; arm64 via the `windows11arm64` page) and Windows 10 — `microsoftIso`,
  see below. Older Windows names (7/8) parse only (`check: null`).

Every source verified live 2026-12-04 (see `findings.md`).

## Windows (`microsoftIso`, `MicrosoftISO.swift`)

- **Check** = one GET of the public page (`software-download/windows11`, `windows10ISO`)
  with a Safari User-Agent: version from "Version 26H2" (highest on the page), product
  edition id from the first `<option value="…">`. The guarded API is not touched.
- **Download** = `MicrosoftISO.link(for:)` at download time, the flow Fido/Rufus use:
  fresh session GUID → `vlscppe.microsoft.com/tags?org_id=y6jn8c31` → `ov-df.microsoft.com/mdt.js`
  (extract `w`, `rticks`) → reply to `ov-df.microsoft.com/?…&w=&mdt=<epoch ms>&rticks=` →
  `getskuinformationbyproductedition` (profile `606624d44113`) → SKU whose `Language`
  matches the file name's language token (`EnglishInternational` = "English (United
  Kingdom)") → `GetProductDownloadLinksBySku` with a windows11 Referer → the option whose
  `DownloadType` is 0 (x32, Windows 10 only), 1 (x64) or 2 (arm64). The signed link lasts ~24 h; size comes from HEAD.
- The file is saved as `Win11_<ver>_<Language>_x64.iso` (`_x32`, `_Arm64`) (Microsoft's historical naming),
  not the link's `Windows11_Client_x64_en-us_<build>.iso`, so the next scan parses it.
- Without the ov-df step the link request fails with `ErrorSettings.SentinelReject`;
  repeated rejects can block an IP for ~24 h, which is why checks never run the handshake.
  A reject surfaces as `MicrosoftError.rejected` with the session id.
- Same version, newer Microsoft re-spin (`_v2`) is not detected: the page only names the
  feature version.

## Running

```bash
swift build -c release                 # the first Mac-side step
.build/release/ventoy-updater-cli list|check|download <index> [--lts] [--replace | --to <folder>]|delete <index> [--yes]
./Scripts/make-bundle.sh               # → build/Ventoy Updater.app (ad-hoc, dev)
./Scripts/make-dmg.sh                  # → build/dist/VentoyUpdater-<version>.dmg
                                       #   (Developer ID signed, notarized, stapled)
```

The app menu has **About Ventoy Updater** (⌘,) — the sibling apps' About mini page:
Support card (PayPal.me/marcodalmoro QR + €1/€5/€10 tier buttons), Report a Bug,
License & code (MIT, © Marcus1571), and a legal disclaimer (unofficial, independent,
no affiliation with the Ventoy project; links to Ventoy go through the href.li
dereferer so no referrer is sent). The QR asset is `assets/paypal-qr.png`,
committed, regenerated by `Scripts/make-qr.swift` only if the PayPal link changes.

## App updates (Sparkle)

Same setup as diskled-plus. The app menu's **Check for Updates…** and a weekly automatic
check read `appcast.xml` from main (`SUFeedURL`); the update is the GitHub Release's DMG,
accepted only with a valid EdDSA signature (private key in the login keychain, shared by
the sibling apps). **Check Images for Updates** (⌘R) is the separate check of the stick.

`sparkle:version` and `CFBundleVersion` are the integer `major*10000 + minor*100 + patch`;
`make-bundle.sh` and `make-appcast.sh` must keep the same formula.

Release order: `make-dmg.sh`, tag `vX.Y.Z` + GitHub Release with the DMG,
`make-appcast.sh X.Y.Z`, then commit and push `appcast.xml` (the DMG must be live first).

## Logging and internals

Rich logging: `os_log` (subsystem `org.ventoy-updater`) plus
`~/Library/Logs/ventoy-updater.log`.

The embedded catalog is found via `Bundle.main` (the .app's `Contents/Resources`,
copied there by `make-bundle.sh`), else the SwiftPM resource bundle next to the
executable; never `Bundle.module`, which traps when that bundle is missing.

Downloads go through `ChunkSink` (URLSession data delegate): each chunk is written and
hashed on the delegate queue, so a slow stick throttles the transfer rather than
buffering it in RAM.

User catalog override (whole-file replacement):
`~/Library/Application Support/ventoy-updater/catalog.json`.
