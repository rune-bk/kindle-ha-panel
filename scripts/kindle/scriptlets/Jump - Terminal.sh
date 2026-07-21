#!/bin/sh
# Tap this in the library to open kterm. Delegates to the shared jump.sh, which
# execs kterm in the FOREGROUND (the KUAL way) so page buttons + autorotate
# restore cleanly when you exit. See docs/07-quick-jump.md.
exec sh /mnt/us/jump.sh term
