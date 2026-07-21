#!/bin/sh
# SSH to your homelab and drop into tmux. Run INSIDE kterm (needs a pty + keyboard),
# e.g. via jump.sh:  kterm -e "sh /mnt/us/homelab-ssh.sh"
KEY=/mnt/us/usbnetlite/etc/dropbear/id_dropbear
HOST=user@homelab                    # use an IP here if 'homelab' doesn't resolve on wifi
REMOTE='tmux attach || tmux new'     # attach to newest tmux session, else start one
if [ -x /mnt/us/koreader/dbclient ]; then DB="/mnt/us/koreader/dbclient"
else DB="/mnt/us/usbnetlite/bin/dropbearmulti dbclient"; fi
[ -f "$KEY" ] || { echo "!! key not found: $KEY"; sleep 3; exit 1; }
exec $DB -t -y -i "$KEY" "$HOST" "$REMOTE"   # -t pty (tmux), -y accept host key
