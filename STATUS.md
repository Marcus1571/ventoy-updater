# STATUS

## Now (v0.1.0)

- Repo created and public; initial implementation committed. **The code has never been
  compiled** — authored headless. First Mac-side step: `swift build -c release`, then
  `./Scripts/make-bundle.sh`, then hand-test against a real Ventoy stick.
- What ships in v0.1.0:
  - Ventoy volume discovery (whole-disk `VTOYEFI` partition check via `diskutil`).
  - ISO parsing: OS name, version, arch, variant from the file name, with a generic
    fallback for unrecognized names (shown as "unrecognized", no update checks).
  - Update checks against 8 distro sources (all verified live 2026-12-03, see
    `findings.md`): Ubuntu (LTS only), Debian, Fedora (JSON), Arch, Tails (JSON),
    Alpine, Kali, Linux Mint. Windows is parse-only (no official ISO source).
  - Download streaming directly onto the Ventoy volume into a hidden
    `.ventoy-updater-tmp/` folder; size verification always, sha256 when the source
    publishes one (Fedora, Tails); free-space pre-check.
  - Replace flow: after a verified download, dialog → Replace (old ISO removed, new
    renamed into place) or Keep both.
  - GUI: windowed app (rescan, check-all, per-row Download with progress bar, status
    line). CLI: `list`, `check`, `download <index> [--replace]`.

## Known limitations / next candidates

- `.img` files (e.g. Tails ships one) are not listed; ISOs only for now.
- Download streams byte-wise into a 1 MiB buffer — works, but throughput on multi-GB
  images is untested; if slow, switch to chunked reads.
- No unit tests yet; the catalog regexes were validated by simulation against the live
  pages (see `findings.md`), the Swift code was not compiled.
- Lubuntu/Xubuntu/Kubuntu/Ubuntu flavors are intentionally excluded from the ubuntu
  rule (would install the wrong desktop); flavor rules are a future addition.
- No app icon; `make-bundle.sh` signs ad-hoc. Notarization pipeline is available
  (operator has paid Apple Developer) but not wired.
- Catalog can be overridden by a user file at
  `~/Library/Application Support/ventoy-updater/catalog.json` (full replacement).
