# 2 · SSH — client *and* server

The Kindle can be both an **SSH server** (you shell *into* it) and an **SSH client**
(it shells *out*, e.g. to your homelab). Both go through **Dropbear**, and Dropbear's key
format is the single biggest trap here.

## Server: usbnetlite (shell *into* the Kindle)

[usbnetlite](https://www.mobileread.com/forums/showthread.php?t=225030) is a lightweight
Dropbear-over-USB/WiFi package. Its config lives at
`/mnt/us/usbnetlite/etc/config`:

```sh
KINDLE_IP=192.168.15.244            # static IP for USB networking
PASSWORD_OVERRIDE_ENABLED="true"
PASSWORD="<default>"                # usbnetlite ships a default root password
ALLOW_PASSWORD_LOGIN="true"
PORT="22"
USE_WIFI="true"                     # <-- bind Dropbear on the WiFi interface too
TWEAK_MAC_ADDRESS="false"
```

Key facts we learned:

- **`USE_WIFI=true`** is what lets you SSH over WiFi (not just USB networking). Toggle
  usbnet on to start Dropbear: KUAL → *USBNetLite → Toggle*, or the `;usbnetwork` search
  command, or `sh /mnt/us/extensions/usbnetlite/bin/usbnetlite.sh toggle_usbnet`.
- Toggling usbnet **drops the USB mass-storage mount** (USB gadget switches modes). WiFi
  SSH is unaffected.
- **Key login:** put your **public** key in
  `/mnt/us/usbnetlite/etc/dropbear/authorized_keys`. Password login also works if enabled.
- The WiFi IP is **DHCP** — it can change on reboot. If SSH suddenly can't reach the
  Kindle but the Kindle can still reach the internet, **the IP changed** (check with
  `ifconfig wlan0`). This bit us repeatedly.

## Client: dbclient (shell *out* to your homelab)

KOReader bundles **`dbclient`** (Dropbear's SSH client) at `/mnt/us/koreader/dbclient`,
plus a private key at `/mnt/us/usbnetlite/etc/dropbear/id_dropbear`. To open a terminal
straight into a homelab tmux session:

```sh
dbclient -t -y -i /mnt/us/usbnetlite/etc/dropbear/id_dropbear \
    user@homelab "tmux attach || tmux new"
```

- `-t` forces a pty (tmux needs it), `-y` auto-accepts the host key on first connect.
- Run it **inside kterm** (`kterm -e "sh /mnt/us/homelab-ssh.sh"`) so you get the
  on-screen keyboard.

## ⚠️ The `dbclient` vs `ssh` key trap (this cost hours)

`~/.ssh/id_dropbear` on your **Mac** is a **Dropbear-format** key. macOS OpenSSH
**cannot parse it** — `ssh -i ~/.ssh/id_dropbear …` fails with
`Load key: invalid format` and silently falls back to your agent.

```mermaid
flowchart TD
    A["ssh -i id_dropbear kindle"] -->|"dropbear-format key"| B["invalid format"]
    B --> C["falls back to ssh-agent / id_rsa"]
    C -->|"agent empty OR ssh-rsa sig rejected<br/>by old dropbear"| D["Permission denied"]
    E["dbclient -i id_dropbear kindle"] -->|"native dropbear key"| F["✅ connects"]
```

**Fixes:**

- From the **Mac**, use **`dbclient`** (`brew install dropbear` gives you `dbclient` +
  `dropbearconvert`), *not* OpenSSH `ssh`:
  ```sh
  dbclient -y -y -i ~/.ssh/id_dropbear root@<kindle-ip> 'command'
  ```
- Or convert the key: `dropbearconvert dropbear openssh id_dropbear id_openssh`.
- If you must use OpenSSH `ssh` with an **RSA** key and the server accepts the key but
  rejects the *signature*, it's the modern-OpenSSH ↔ old-Dropbear algorithm mismatch:
  add `-o PubkeyAcceptedAlgorithms=+ssh-rsa -o HostKeyAlgorithms=+ssh-rsa`.

## Bonus: the Mac → Kindle → homelab chain

Because the Kindle can `dbclient` to the homelab, you can reach the homelab **through**
the Kindle from your Mac — handy for deploying to a homelab you can't SSH to directly:

```sh
dbclient -i ~/.ssh/id_dropbear -y -y root@<kindle-ip> \
  '/mnt/us/koreader/dbclient -y -y -i /mnt/us/usbnetlite/etc/dropbear/id_dropbear \
   user@homelab "docker ps"'
```

Transfer files through the chain with `base64` (avoids nested-quote hell across three
shells). Wrap the outer `dbclient` in a timeout so a sleeping Kindle can't hang you:

```sh
perl -e 'alarm 30; exec @ARGV' dbclient -i ~/.ssh/id_dropbear -y -y root@<kindle-ip> '…'
```

> Note: the homelab login shell was **zsh**, which mangles `=`/`===` in remote command
> strings — avoid them.

Next: [System internals →](03-system-internals.md)
