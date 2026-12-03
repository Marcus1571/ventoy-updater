# findings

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
  `aarch64`; i386/i686/x86 → `i386`. Missing arch (e.g. Mint "64bit") stays empty.
- Fedora version needs its own pattern: file names carry `40-1.14` (release-compose);
  the generic pattern would report `1.14`.
- Ubuntu's LTS filter is (even year AND minor == 04): excludes the .10 Octobers *and*
  odd-year April interims like 23.04/25.04, includes future 26.04.
- Ubuntu flavors (kubuntu/lubuntu/xubuntu/edubuntu/ubuntu-mate/…) are excluded by
  `notMatch` — the ubuntu checker would serve the GNOME desktop ISO to a flavor user.
- Windows ISOs: no official direct-download source; rule is parse-only (`check: null`).
