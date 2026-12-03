# KB — ventoy-updater

## Feature map

| Capability | Where |
|---|---|
| Find Ventoy volumes | `VentoyDisk.discover()` — volume whose whole disk (`ParentWholeDisk` from `diskutil info -plist`) carries Ventoy's marker partition in `diskutil list -plist`: named `VTOYEFI` (GPT install) or unnamed type `0xEF` of exactly 32 MiB (MBR install; macOS mounts no file system there) |
| List ISOs | `VentoyDisk.isoFiles(in:)` — top-level `*.iso` with sizes, skipping AppleDouble `._*` sidecars macOS writes on exFAT |
| Parse a file name | `ISOParser.parse(fileName:sizeBytes:fileURL:catalog:)` → OS name, version, arch, variant; generic fallback keeps unknown names visible |
| Check for a newer release | `UpdateChecker.latest(for:rule:)` |
| Download onto the stick | `Downloader.download(candidate:volume:progress:)` — streams into `<volume>/.ventoy-updater-tmp/<name>.part` |
| Finish the update | `Downloader.replace(oldURL:downloadedTemp:)` or `.keepBoth(...)` — old ISO only removed *after* the new one is on the volume and verified |

## Catalog schema (`Sources/VentoyUpdaterCore/Resources/Catalog.json`)

Rule fields: `id`, `name`, `match` (any substring, case-insensitive; first rule wins —
order the array most-specific first), `notMatch` (optional exclusions),
`versionPattern` / `variantPattern` (optional overrides of the generic regexes),
`check` (null = parse-only, GUI shows "no update source").

`check` fields:
- `kind`: `listing` | `fedoraReleases` | `tailsLatest`
- `url`: source; `{arch}` is substituted (default tokens: x86_64→amd64, aarch64→arm64,
  i386→i386; override per rule with `archDirTokens`)
- `versionDirPattern`: optional stage-1 walk — regex over hrefs (group 1 = version),
  e.g. `^([0-9]+\.[0-9]+)/$`; the stage-2 URL is `url + <dir href>`. The 3 newest dirs
  are tried in turn; the first holding a matching ISO wins (empty placeholders skipped)
- `versionDirFilter`: `lts` = the rule has an LTS track (even year + minor `.04`,
  Ubuntu). The main offer ignores it (newest release); the LTS candidate uses it and is
  shown as a second, grey offer when it differs from the newest and is newer than the
  ISO on the stick (`UpdateChecker.state`, `UpdateState.updateAvailable(_, lts:)`)
- `isoPattern`: final-stage href filter (anchors may use the trailing `/` or `.iso$`)
- `archFilter`: true = only hrefs whose arch token matches the parsed ISO arch
- `variantUrls`: listing only, optional — parsed variant → alternate base URL (same
  `{arch}` rules), e.g. Debian `dvd` → `…/current/{arch}/iso-dvd/`
- `archUrls`: listing only, optional — parsed arch → alternate base URL (wins over
  `variantUrls`), e.g. Ubuntu `aarch64` → cdimage.ubuntu.com
- `{dir}` in any listing base URL: where the stage-1 version dir is inserted when it is
  not the last segment (`…/releases/{dir}release/`); without it the dir is appended

Listing candidates must also carry the parsed variant as a token (`live-server` never
gets `desktop`, `dvd` never gets `netinst`). When nothing matches, the row reads
"no matching release at source", not "up to date".
- `variantPreference`: fedoraReleases only, when the disk ISO has no parseable variant

Version comparison is numeric-aware (`1.10` > `1.9`, `2026.12` > `2026.3`). Candidates
with `rc`/`beta`/`alpha`/`test` in the version are never selected.

## Supported distros (v1)

Ubuntu (newest release + LTS alternative), Debian, Fedora, Arch Linux, Tails, Alpine, Kali, Linux Mint — every
source verified live 2026-12-03 (see `findings.md`). Windows ISOs parse (name/version/
arch) but have no update source: Microsoft has no direct official ISO download.

## Running

```bash
swift build -c release                 # the first Mac-side step
.build/release/ventoy-updater-cli list|check|download <index> [--replace]
./Scripts/make-bundle.sh               # → build/Ventoy Updater.app
```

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
