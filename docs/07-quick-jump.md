# 7 · Quick-jump: library ⇄ terminal ⇄ homelab

A one-tap way to bounce between your **book**, a **terminal** (kterm), and an SSH
session on your **homelab** — launched straight from the library, no KUAL diving.

- [`scripts/kindle/jump.sh`](../scripts/kindle/jump.sh) — the dispatcher
- [`scripts/kindle/scriptlets/`](../scripts/kindle/scriptlets/) — the tappable library items
- [`scripts/kindle/homelab-ssh.sh`](../scripts/kindle/homelab-ssh.sh) — the SSH-into-tmux step

## What it does

Drop the `.sh` files from [`scriptlets/`](../scripts/kindle/scriptlets/) into
`/mnt/us/documents` and they show up as tappable "books":

| Tap | Result |
|-----|--------|
| **Jump - Terminal** | opens kterm |
| **Jump - Homelab** | opens kterm and SSHes into the homelab, dropping into `tmux` |

`jump.sh` also toggles **back to your last-read book** from a terminal, and can
open the current book by ASIN (it learns the working `lipc` open-recipe once and
caches it — see [system internals](03-system-internals.md) for the KPP book-open
call).

### The homelab round-trip

```
tap "Jump - Homelab"  ─▶  kterm + ssh + tmux attach
       ▲                          │
       │  tap again to reattach   │  Ctrl-b d  (detach)
       └──────────  library  ◀────┘   kterm closes, buttons/rotation intact
```

Detaching (`Ctrl-b d` on kterm's on-screen keyboard) ends the SSH command, so
kterm exits and you land back in the library — while the tmux session keeps
running on the homelab. Re-tapping reattaches it. `REMOTE='tmux attach || tmux new'`
makes the first tap create the session and every later tap resume it.

## The one lesson that matters: launch **foreground**, never background

This cost a string of frozen readers and forced reboots, so it gets its own
heading.

**Launch kterm the same way KUAL does — in the foreground — and let it *replace*
the launching shell (`exec`). Never background it (`&`) from a scriptlet.**

```sh
# ✓  correct — kterm becomes the foreground app; awesome restores input on exit
exec /mnt/us/extensions/kterm/bin/kterm.sh -e "sh /mnt/us/homelab-ssh.sh"

# ✗  wrong — orphaned kterm; the reader's page buttons + autorotate die until reboot
"$KTERM" -e "sh /mnt/us/homelab-ssh.sh" >/dev/null 2>&1 &
```

Why the `&` version breaks things: a backgrounded kterm is **orphaned** the instant
the scriptlet exits. The framework (`appmgrd`/`awesome`) never registers it as the
foreground app, so when it dies nothing hands input focus and the accelerometer
(`event6`) / page-buttons (`event3`) back to the reader. Symptom: **autorotate and
the physical page buttons stop working in the reader, and only a reboot fixes it.**

`exec`-ing in the foreground makes the scriptlet behave exactly like KUAL running
`bin/kterm.sh` as its menu action: kterm is the process the launcher waits on, and
exiting it returns cleanly. Same rule applies to `open_kterm`/`open_homelab` inside
`jump.sh`. See [gotchas → foreground-launch](06-gotchas.md#launch-native-apps-foreground-never-background-from-a-scriptlet).

> **Debugging tip.** If rotation is already broken when you start testing, you
> can't judge a fix — the degradation persists across attempts. **Reboot to get a
> clean baseline first**, confirm buttons/rotation work in the reader, *then* run
> the jump and re-check. Verdict = "worked before the jump" vs "still works after".

## Why not a fancier switcher?

The "proper" way to own the screen without any of this is a real awesome-managed
window (the `L:A_N:application_…` layer scheme —
[kindlemodding.org · awesome window manager](https://kindlemodding.org/kindle-dev/awesome-window-manager/);
see also [system internals](03-system-internals.md#the-framework-and-how-to-get-out-of-its-way)).
kterm is *already* such a native app, so the trick is simply to launch it like one
(foreground) rather than wrapping it in a backgrounded shell. No native rewrite
needed for the terminal — only the panel would benefit from going full managed-window.

← Back to [README](../README.md) · Next: [Gotchas →](06-gotchas.md)
