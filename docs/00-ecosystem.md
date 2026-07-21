# 0 · The Kindle jailbreak ecosystem (a primer)

Before the how-to, the lay of the land. The Kindle-hacking world is a small stack of tools
with confusing names that all build on each other. This page is the glossary + mental model
so the rest of the guide (and every forum thread you'll read) makes sense.

> **The one source of truth:** [**kindlemodding.org**](https://kindlemodding.org/) and the
> [**MobileRead forums**](https://www.mobileread.com/forums/). This repo is *field notes* on
> top of their work — when in doubt, believe them, not us.

## What "jailbreaking" actually gets you

A jailbreak gives you **root** and the ability to run **homebrew** the stock firmware would
never allow. In practice that means:

- Custom **screensavers** and **fonts** (even on firmware without native font support)
- Homebrew **apps, games, utilities** — and your own scripts (this repo's whole point)
- **Downgrading** firmware, disabling **OTA** updates
- A real **shell** on the device (terminal + SSH)

The cost/risks are real and worth stating plainly: it can **void your warranty**, a bad step
can **brick** the device, and an **OTA update can silently wipe** your mods (see
[persistence](#persistence-vs-ota-what-survives) below). None of this is Amazon-supported.

**Finding *your* jailbreak** depends on your exact **model + firmware version** — the exploit
that works on a 2019 Oasis on 5.18.2 is not the one for a 2024 Paperwhite. The methods have
playful names (SpringBreak, AdBreak, Nosebleed, Sanctuary, **WinterBreak**, WinterBreak2, …);
you don't pick one by taste, you look yours up:

- 👉 [**kindlemodding.org · Find your jailbreak**](https://kindlemodding.org/jailbreaking/)
- 👉 [**kindlemodding.org · Kindle models**](https://kindlemodding.org/kindle-models.html) — identify the device *first*

## The tool stack (glossary)

The names that trip everyone up, top to bottom:

| Tool | Full name | What it is | You use it to… |
|------|-----------|------------|----------------|
| **KUAL** | **K**indle **U**nified **A**pplication **L**auncher | A launcher "app"/book that lists **extensions** (folders under `/mnt/us/extensions/`, each with a `menu.json`) and runs their shell actions | Launch every homebrew tool from one menu |
| **MRPI** | **M**obile**R**ead **P**ackage **I**nstaller | A KUAL helper ("*Install MR Packages*") that installs **`.bin` update packages** dropped into the `/mnt/us/mrpackages/` folder | Install extensions/packages without the "Update Your Kindle" dance |
| **Hotfix** | — | A small mod that **re-applies your tweaks on every boot** and enables things like [scriptlets](#scriptlets) | Make customizations **persist** |
| **Scriptlets** | — | The hotfix's `sh_integration`: any **`.sh` in `/mnt/us/documents`** shows up as a tappable "book" that runs as root | One-tap launch from the library (this repo's jump + panel tiles) |
| **KTerm** | Kindle Terminal | An on-device **terminal emulator** (X app) with an on-screen keyboard | Type commands directly on the Kindle |
| **usbnetlite / USBNetwork** | — | A **Dropbear SSH server** over USB and/or WiFi | SSH *into* the Kindle |
| **KOReader** | — | A full-featured **document reader** — and, for us, a goldmine of bundled tools/fonts | Read open formats; borrow `fbink`/`luajit`/`dbclient`/fonts |
| **Snapshots** | — | Backup/restore of the userstore state | Roll back a broken mod |
| **LanguageBreak** | — | A large customization pack (fonts, tweaks) | Custom fonts on font-less firmware |

### How the pieces fit

```mermaid
flowchart TD
    JB["Jailbreak<br/>(WinterBreak / your method)"] --> HF["Hotfix<br/>(persist mods, enable scriptlets)"]
    HF --> KM["KUAL + MRPI<br/>(launcher + installer)"]
    KM --> EXT["Extensions in /mnt/us/extensions/"]
    EXT --> KT["KTerm<br/>(terminal)"]
    EXT --> UN["usbnetlite<br/>(SSH server)"]
    EXT --> KO["KOReader<br/>(reader + fbink/luajit/dbclient/fonts)"]
    HF --> SC["Scriptlets in /mnt/us/documents<br/>(tap-to-run .sh)"]
    SC --> APP["Your homebrew:<br/>jump.sh · ha-panel.sh"]
    KO -. borrow tools .-> APP
```

Read that as an install order: **jailbreak → hotfix → KUAL+MRPI → install the extensions you
want → build your own on top.** The [jailbreak page](01-jailbreak.md) walks the concrete steps.

## KOReader & the DRM reality (important)

[KOReader](https://github.com/koreader/koreader) is the community reader — better typography,
formats, and hackability than the stock reader. But there's a catch people hit constantly:

> **KOReader cannot open DRM-protected Amazon books.** It reads *open* formats — EPUB, PDF,
> CBZ/CBR, DjVu, FB2, plain MOBI/AZW3 **without DRM** — but a book you *bought* from Amazon is
> encrypted (AZW/**KFX**), and KOReader will refuse it.

To read purchased books in KOReader you must **strip the DRM first**, on a computer, before
copying the file over:

1. Get the file DRM-free with **Calibre + the DeDRM plugin** (`AZW`/`AZW3` de-DRM cleanly;
   `KFX` is newer and harder).
2. Convert to **EPUB** (the most portable format) and copy it to the Kindle.
3. Open it in KOReader.

Caveats worth knowing (the landscape shifted in 2025): Amazon **removed "Download & Transfer
via USB"** in Feb 2025, and books bought after ~April 2025 use a **newer encryption** current
DeDRM can't handle — so grab/de-DRM your library sooner rather than later, and keep the stock
reader around for anything you can't convert. (We don't host tools or link piracy here — this
is about *your own* purchased books; check your local law.)

**What this project borrows from KOReader** (it ships a lot of useful ARM binaries + fonts):

| Borrowed | Path | Used for |
|---|---|---|
| `fbink` | `/mnt/us/koreader/fbink` | draw text/rects to e-ink (⚠️ its build has **image support off** — use `/mnt/us/libkh/bin/fbink -g` for PNGs) |
| `luajit` | `/mnt/us/koreader/…` | the `EVIOCGRAB` touch grabber ([`grab.lua`](../scripts/kindle/grab.lua)) |
| `dbclient` | `/mnt/us/koreader/dbclient` | SSH *out* to the homelab |
| fonts | `/mnt/us/koreader/fonts/…` | NotoSans for panel text, **Nerd-Font `symbols.ttf`** for weather glyphs |

Details + gotchas in [system internals](03-system-internals.md) and [gotchas](06-gotchas.md).

## Persistence vs OTA (what survives)

The single most useful mental model for *not losing your work*:

| Lives on… | Survives reboot? | Survives OTA? | Put here… |
|---|---|---|---|
| **`/mnt/us`** (userstore) | ✅ | ✅ | all your scripts, extensions, KOReader |
| **rootfs** (`/app`, `/etc/upstart`, `/usr`) | ✅ | ❌ **wiped** | only things that *must* (re-apply after updates) |

So: **keep everything you can under `/mnt/us`**, disable OTA, and let the **hotfix** re-apply
the few rootfs tweaks on boot. Docker services with `--restart unless-stopped` on your homelab
are the other durable half (see [homelab services](05-homelab-services.md)).

## Where to actually learn this

- [**kindlemodding.org**](https://kindlemodding.org/) — the modern, maintained oracle
  ([jailbreaking](https://kindlemodding.org/jailbreaking/) ·
  [KUAL & MRPI](https://kindlemodding.org/jailbreaking/post-jailbreak/installing-kual-mrpi/) ·
  [hotfix](https://kindlemodding.org/jailbreaking/post-jailbreak/setting-up-a-hotfix/) ·
  [scriptlets](https://kindlemodding.org/kindle-dev/scriptlets.html) ·
  [awesome WM](https://kindlemodding.org/kindle-dev/awesome-window-manager/) ·
  [SDK/toolchain](https://kindlemodding.org/kindle-dev/kindle-sdk.html))
- [**MobileRead Forums**](https://www.mobileread.com/forums/) — the archive where all of this
  was invented ([MRPI thread](https://www.mobileread.com/forums/showthread.php?t=251143))
- [**KOReader**](https://github.com/koreader/koreader) · [**FBInk**](https://github.com/NiLuJe/FBInk) · [**Dropbear**](https://matt.ucc.asn.au/dropbear/dropbear.html)

Next: [Jailbreak →](01-jailbreak.md)
