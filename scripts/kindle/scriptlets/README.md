# Library scriptlets

Copy these `.sh` files into `/mnt/us/documents` on the Kindle. With the
[scriptlets hotfix](https://kindlemodding.org/kindle-dev/scriptlets.html) installed,
each shows up as a tappable "book" in the library that runs the script.

| File | Needs |
|------|-------|
| `Jump - Terminal.sh` | `jump.sh` at `/mnt/us/jump.sh`, kterm installed |
| `Jump - Homelab.sh`  | kterm + `homelab-ssh.sh` at `/mnt/us/homelab-ssh.sh` (edit the host/key first) |

Both launch kterm in the **foreground** on purpose — see
[docs/07-quick-jump.md](../../../docs/07-quick-jump.md) for why backgrounding it
breaks the reader's buttons and autorotate.
