# 1 · Jailbreaking the Kindle

> ## 👉 Start here: [kindlemodding.org/jailbreaking](https://kindlemodding.org/jailbreaking/)
>
> **This is the oracle. Do not follow random old MobileRead threads.** The jailbreak that
> works depends entirely on your **model + firmware version**, and it changes over time.
>
> 1. **[Find your model](https://kindlemodding.org/kindle-models.html)** — identify exactly
>    which Kindle you have.
> 2. **[Find your jailbreak](https://kindlemodding.org/jailbreaking/)** — the guide routes
>    you to the correct exploit for that model/firmware.
> 3. **[Set up a hotfix](https://kindlemodding.org/jailbreaking/post-jailbreak/setting-up-a-hotfix/)**
>    so it survives reboots and OTA.
>
> The KindleModding [Discord](https://kindlemodding.org/) is the place to ask when stuck.

Target device *in this repo*: **Kindle Oasis 3 (10th gen)**, firmware **5.18.2** (the "KPP"
era — the reader is now the *Kindle Plus Platform* app, not the old Java framework). Your
device may differ — **let the guide above pick your path**, then come back here for what to
do *after* you have root.

This page is a map of the post-jailbreak pieces and what each one gives you. New to the
terminology (KUAL, MRPI, hotfix, scriptlets)? Read the [ecosystem primer](00-ecosystem.md)
first — this page is the concrete *steps*, that one is the *concepts*.

## The pieces

```mermaid
flowchart TD
    jb["Jailbreak<br/>(exploit → root)"] --> hotfix["Hotfix<br/>persists JB across reboot/OTA"]
    hotfix --> shint["sh_integration<br/>run .sh files as root"]
    hotfix --> kual["KUAL<br/>app launcher menu"]
    shint --> scriptlets["Scriptlets:<br/>any .sh in /mnt/us/documents<br/>appears in the library, tap to run"]
    kual --> ext["Extensions in<br/>/mnt/us/extensions/*"]
```

- **Jailbreak** — gets you root. Follow the current guide for your model/firmware at
  <https://kindlemodding.org/jailbreaking/>.
- **Hotfix** — makes the jailbreak survive reboots (and re-applies logic). Set this up:
  <https://kindlemodding.org/jailbreaking/post-jailbreak/setting-up-a-hotfix/>.
  It installs **`sh_integration`** (run shell scripts as root) and modifies `appreg.db`.
- **KUAL** (Kindle Unified Application Launcher) — a menu app; extensions live in
  `/mnt/us/extensions/<name>/` with a `menu.json` / `config.xml`.

## Two ways to run your own code (no SSH needed yet)

### Scriptlets — the easiest trigger

> 📖 Authoritative doc: **[kindlemodding.org · scriptlets](https://kindlemodding.org/kindle-dev/scriptlets.html)**

Any `*.sh` file dropped in **`/mnt/us/documents/`** is indexed like a book and shows up
in your **library**. Tap it → `sh_integration` runs it **as root**. This is how the
"Run hotfix" item works, and it's how we launch the panel:

```sh
# /mnt/us/documents/HA Panel.sh
#!/bin/sh
exec sh /mnt/us/ha-panel.sh
```

To make a new scriptlet appear without ejecting USB, trigger a library rescan:

```sh
lipc-set-prop com.lab126.scanner doFullScan 1
```

### Search-bar commands (`;command`)

Typing `;something` in the search bar runs a mapped script **as root**, args passed through
like a shell. The maps live on the **read-only rootfs**:

- `/app/kpp_app_cmds.json`
- `/usr/share/app/kpp_sys_cmds.json`

Format is trivial: `{ ";jump": "/mnt/us/jump.sh" }`. Note: **many are built in already** —
`;term` launches kterm, plus `;launcher`, `;ui`, `;debugon`, etc. See
[gotchas](06-gotchas.md) for why editing these is fiddly (RO rootfs + it can break the
search keyboard if you malform the JSON).

## What "jailbroken" actually gets you

Root (busybox `ash`), write access to `/mnt/us` (survives OTA), `mntroot rw` to carefully
touch the OTA-wiped rootfs, and the ability to install **KUAL extensions**. See the
[ecosystem primer](00-ecosystem.md#persistence-vs-ota-what-survives) for the full
userstore-vs-rootfs persistence model.

Install at minimum:
- **KOReader** — you get `fbink`, `luajit`, fonts, and `dbclient` for free (we lean on all of these).
- **kterm** — an on-screen terminal, invaluable before SSH works.
- **usbnetlite** — SSH (see [next guide](02-ssh-setup.md)).

Next: [SSH client & server →](02-ssh-setup.md)
