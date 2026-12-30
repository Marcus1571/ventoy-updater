# ventoy-updater

> **Unofficial, independent project.** Ventoy Updater is a third-party tool. It is
> not affiliated with, associated with, authorized by, endorsed by, or in any way
> officially connected to the Ventoy project or its maintainers. The name "Ventoy"
> appears only to describe what the tool is for; the name and any related
> trademarks belong to their respective owners. This repository contains none of
> Ventoy's software and modifies none of it. If you want Ventoy itself — or
> anything about it — please visit the [official website](https://href.li/?https://www.ventoy.net/)
> and download it from its own source. This tool only manages ISO files already on
> your own USB disk; it ships with no warranty (see [LICENSE](LICENSE)).

A native macOS app for keeping the ISOs on a [Ventoy](https://href.li/?https://www.ventoy.net/) USB disk
current. Plug the stick in and it reads the ISOs — not just file names, but the real
OS, version, architecture and variant carried in each name — checks each distro's
official source for a newer release, and downloads the new ISO **straight onto the
Ventoy volume**, without a detour through the Mac. At the end you choose: **Replace** (old ISO gone,
new one in place) or keep both.

It ships with verified update rules for Ubuntu and its Kubuntu, Xubuntu and Lubuntu
flavours (newest release, with the LTS offered alongside), Debian, Fedora, Arch Linux,
Tails, Alpine, Kali, Linux Mint, MX Linux and Omarchy ([full list](KB.md#supported-distros-v1)),
plus Windows 10 and 11 straight from Microsoft's own download service ([how](KB.md#windows-microsoftiso-microsoftisoswift)). Anything it can't recognize is still listed; its
parsing engine and every rule live in one editable catalog — [KB.md](KB.md) documents
the schema, [STATUS.md](STATUS.md) where development stands.

Want an image somewhere else? **Download to…** on any row saves the current release from
its official source into [a folder of your choice](KB.md#feature-map), so you never have
to hunt for it on the distro's website.

Also included: a scriptable CLI with the same engine (`list`, `check`,
`download <index> [--lts] [--replace | --to <folder>]`, `delete <index> [--yes]`), and a guarded way to
remove an ISO you no longer want — a Delete button per row in the GUI (confirmation
first) or the CLI — see [KB.md#running](KB.md#running).

## Install

Download the DMG from the [Releases page](https://github.com/Marcus1571/ventoy-updater/releases)
(latest), open it, and drag **Ventoy Updater** into Applications. It is Developer ID
signed and notarized, so Gatekeeper opens it normally on any Mac. Plug in a Ventoy
stick and the app lists what's on it. From 1.7.0 on, the app
[updates itself](KB.md#app-updates-sparkle).

## Build from source

SwiftPM only, no Xcode project:

```bash
swift build -c release
./Scripts/make-bundle.sh   # → build/Ventoy Updater.app
```

`Scripts/make-dmg.sh` builds the distribution DMG — Developer ID signed, notarized
and stapled — into `build/dist/`.

MIT licensed.
