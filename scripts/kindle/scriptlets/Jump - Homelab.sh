#!/bin/sh
# Tap in the library to open kterm and SSH into the homelab (tmux).
#
# Launched the SAME way KUAL launches kterm: exec kterm.sh in the FOREGROUND so
# kterm *replaces* this scriptlet shell and becomes the foreground app. That is
# what lets awesome manage its window and restore the page buttons + autorotate
# cleanly when you exit. Do NOT background it (`&`) — an orphaned kterm never
# becomes foreground and leaves the reader's input half-broken (needs a reboot).
#
# Round-trip: tap this -> work in tmux -> detach (Ctrl-b d) -> kterm closes ->
# back in the library with buttons/rotation intact. Tap again to reattach.
exec /mnt/us/extensions/kterm/bin/kterm.sh -e "sh /mnt/us/homelab-ssh.sh"
