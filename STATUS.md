# STATUS

## Now (v0.1.1 — handoff to Claude Code on the Mac)

Repo is fully set up; the authoring session was headless (no Swift toolchain where it
ran), so **compilation and GUI hand-testing are the next step**, on the Mac checkout
`~/src/ventoy-updater`. Start with `swift build -c release` (details in AGENTS.md).

Compile history so far (macOS 27.2, Xcode toolchain, arm64):
- First build failed: top-level `main.swift` called the MainActor-isolated
  `AppDelegate()` from a nonisolated context. Fixed: entry wrapped in
  `MainActor.assumeIsolated { ... }`, `AppDelegate` marked `@MainActor`,
  `AppModel.promptReplace` de-`nonisolated` (NSAlert calls are MainActor-isolated).
- No clean build achieved yet — the fixes above are unverified. If `swift build`
  still fails, work through the compiler output; do not assume anything else is wrong.

Handoff notes:
- Checkout: `~/src/ventoy-updater`; repo-local git identity already set
  (Marcus1571 + noreply email).
- The global gitleaks hook prints a harmless "git-lfs was not found" warning on
  checkout — ignore it.
- `.build/` is gitignored; never commit build outputs.
- An AGENTS.md handoff section edit was blocked by a session permission timeout;
  AGENTS.md still carries the standing working rules, STATUS.md (this file) carries
  the current state.

## What ships in v0.1.1

- Ventoy volume discovery (whole-disk `VTOYEFI` partition check via `diskutil`).
- ISO parsing: OS name, version, arch, variant from the file name; unrecognized names
  still listed ("unrecognized", no update checks).
- Update checks against 8 distro sources, all verified live 2026-12-03 with the exact
  regexes, via a simulated checker (see `findings.md`): Ubuntu (LTS only), Debian,
  Fedora (JSON), Arch, Tails (JSON), Alpine, Kali, Linux Mint. Windows is parse-only.
- Download streams directly onto the Ventoy volume into hidden `.ventoy-updater-tmp/`;
  size verification always, sha256 when published (Fedora, Tails); free-space pre-check.
- Replace flow after a verified download: Replace (old ISO removed, new in place) or
  Keep both. Old ISO is never removed before the new one is on the volume.
- GUI: windowed app — rescan, check-all, per-row Download + progress, status line.
- CLI: `list`, `check`, `download <index> [--replace]`.

## Known limitations / next candidates

- `.img` files (Tails ships one) are not listed; ISOs only.
- Download streams byte-wise into a 1 MiB buffer — throughput on multi-GB images
  untested; switch to chunked reads if slow.
- No unit tests yet; catalog regexes validated by simulation against the live pages.
- Ubuntu flavors (kubuntu/lubuntu/…) excluded from the ubuntu rule on purpose; flavor
  rules are future work.
- No app icon; ad-hoc signing only; notarization pipeline available but not wired.
- Catalog override file:
  `~/Library/Application Support/ventoy-updater/catalog.json` (full replacement).
