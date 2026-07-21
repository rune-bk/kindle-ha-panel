#!/bin/sh
# jump.sh - quickjump between your latest book and kterm on a Kindle (5.18.2 / KPP).
#
#   sh /mnt/us/jump.sh          # toggle: in reader -> kterm ; else -> open latest book
#   sh /mnt/us/jump.sh book     # open latest book
#   sh /mnt/us/jump.sh term     # launch/foreground kterm
#   sh /mnt/us/jump.sh cur      # print what "latest book" resolves to
#   sh /mnt/us/jump.sh relearn  # forget cached open-recipe, force the 30s capture
#
# How "open book" works: the reader on this firmware is the KPP app, so the old
# app://com.lab126.booklet.reader handler is gone. We try a set of known open
# calls; whichever actually foregrounds the reader is CACHED (as a template with
# the ASIN swapped out) so next time we skip straight to it. If none of the
# built-ins work, we capture the real call live and learn it.
#
# READ-ONLY except: it writes its recipe cache and a capture log (paths below).

CACHE=/mnt/us/.quickjump.recipe      # learned "src|prop|valuetemplate"
CAPRAW=/mnt/us/.quickjump.capture    # raw lipc capture from relearn
CAPSECS=30
KTERM=/mnt/us/extensions/kterm/bin/kterm.sh
CCDB=/var/local/cc.db

# built-in open recipes, tried in order. __ASIN__/__TYPE__ get substituted.
RECIPES='com.lab126.readnow|openBook|__ASIN__
com.lab126.readnow|openBook|{"asin":"__ASIN__","type":"__TYPE__"}
com.lab126.kppReader|openDocumentWithParams|{"asin":"__ASIN__","type":"__TYPE__"}
com.lab126.appmgrd|start|app://com.lab126.booklet.reader?asin=__ASIN__&t=__TYPE__'

# ---------- helpers ----------
active() { lipc-get-prop com.lab126.appmgrd activeApp 2>/dev/null; }
is_reader() { case "$(active)" in *reader*|*kpp*|*booklet.reader*) return 0;; esac; return 1; }

latest_book() {
  # echoes: ASIN|TYPE|TITLE  for the most-recently-read actual book
  [ -f "$CCDB" ] || return 1
  sqlite3 "$CCDB" "select coalesce(p_cdeKey,'')||'|'||coalesce(p_cdeType,'')||'|'||coalesce(p_titles_0_nominal,'') \
    from Entries \
    where (p_mimeType like '%book%' or p_mimeType like '%pdf%' or p_cdeType='EBOK') \
      and coalesce(p_titles_0_nominal,'') not in ('KUAL','kterm','') \
    order by p_lastAccess desc limit 1;" 2>/dev/null
}

fire() { # src prop value  -> invoke, wait, return 0 if reader came up
  before="$(active)"
  echo "  -> lipc-set-prop $1 $2 '$3'"
  lipc-set-prop "$1" "$2" "$3" 2>/dev/null
  sleep 2
  is_reader && return 0
  # also count it as success if the foreground app changed away from home/kterm
  now="$(active)"
  [ -n "$now" ] && [ "$now" != "$before" ] && case "$now" in *home*|*kterm*) return 1;; *) return 0;; esac
  return 1
}

subst() { echo "$1" | sed "s/__ASIN__/$2/g; s/__TYPE__/$3/g"; }

open_book() {
  info="$(latest_book)"
  [ -n "$info" ] || { echo "!! couldn't find a book in cc.db"; return 1; }
  ASIN="${info%%|*}"; rest="${info#*|}"; TYPE="${rest%%|*}"; TITLE="${rest#*|}"
  echo "Latest book: $TITLE  (ASIN=$ASIN, type=$TYPE)"

  # 1) cached recipe first
  if [ -f "$CACHE" ]; then
    tmpl="$(cat "$CACHE")"
    src="${tmpl%%|*}"; r="${tmpl#*|}"; prop="${r%%|*}"; val="$(subst "${r#*|}" "$ASIN" "$TYPE")"
    echo "Using cached recipe:"
    fire "$src" "$prop" "$val" && { echo "OK (cached)."; return 0; }
    echo "Cached recipe didn't fire; retrying built-ins..."
  fi

  # 2) built-in quick wins
  echo "$RECIPES" | while IFS= read -r tmpl; do
    [ -n "$tmpl" ] || continue
    src="${tmpl%%|*}"; r="${tmpl#*|}"; prop="${r%%|*}"; val="$(subst "${r#*|}" "$ASIN" "$TYPE")"
    echo "Trying: $src $prop"
    if fire "$src" "$prop" "$val"; then
      echo "$src|$prop|${r#*|}" > "$CACHE"
      echo "OK. Cached this recipe for next time."
      exit 0   # exits the subshell
    fi
  done
  # detect subshell success
  is_reader && { echo "Book is open."; return 0; }

  # 3) nothing worked -> learn it live
  echo ""
  echo "None of the built-ins opened it. Switching to LEARN mode."
  learn_open "$ASIN" "$TYPE"
}

learn_open() { # ASIN TYPE
  ASIN="$1"; TYPE="$2"
  echo ">>> OPEN '$3' / your book BY HAND now. Capturing for ${CAPSECS}s..."
  : > "$CAPRAW"
  P=""
  for s in com.lab126.readnow com.lab126.kppReader com.lab126.appmgrd com.lab126.booklet.home; do
    ( lipc-wait-event -m -t "$s" '*' 2>&1 | sed "s/^/$s /" >> "$CAPRAW" ) &
    P="$P $!"
  done
  i="$CAPSECS"; while [ "$i" -gt 0 ]; do printf '\r  ...%2ss - open the book ' "$i"; sleep 1; i=$((i-1)); done; echo ""
  kill $P 2>/dev/null

  # try to extract the open call and turn it into a reusable template
  line="$(grep -aE 'openBook|openDocumentWithParams|booklet\.reader|[[:space:]]start[[:space:]]' "$CAPRAW" | grep -a "$ASIN" | head -1)"
  [ -n "$line" ] || line="$(grep -aE 'openBook|openDocumentWithParams' "$CAPRAW" | head -1)"
  if [ -n "$line" ]; then
    esrc="$(echo "$line" | awk '{print $1}')"
    eprop="$(echo "$line" | awk '{print $2}')"
    eval_="$(echo "$line" | cut -d' ' -f3- )"
    # normalise: strip a leading '=' and surrounding quotes lipc sometimes prints
    eval_="$(echo "$eval_" | sed 's/^= *//; s/^"//; s/"$//')"
    tmpl_val="$(echo "$eval_" | sed "s/$ASIN/__ASIN__/g; s/$TYPE/__TYPE__/g")"
    echo "$esrc|$eprop|$tmpl_val" > "$CACHE"
    echo ""
    echo "Learned + cached this open call:"
    echo "  lipc-set-prop $esrc $eprop '$eval_'"
    echo "Run 'sh /mnt/us/jump.sh book' again to use it."
  else
    echo ""
    echo "Couldn't auto-extract. Raw capture saved to $CAPRAW"
    echo "Paste the line containing $ASIN and I'll finish the recipe."
  fi
}

open_kterm() {
  echo "Launching kterm..."
  [ -x "$KTERM" ] || { echo "!! $KTERM not found/executable"; return 1; }
  # exec in the FOREGROUND (the KUAL way): kterm replaces this shell and becomes
  # the foreground app, so awesome restores buttons/autorotate when it exits.
  # Backgrounding it (`&`) orphans kterm and leaves the reader's input broken.
  exec "$KTERM" >/dev/null 2>&1
}

open_homelab() {
  echo "Opening kterm -> homelab (tmux)..."
  [ -x "$KTERM" ] || { echo "!! $KTERM not found/executable"; return 1; }
  # -e runs our SSH script inside the on-screen terminal (keyboard + pty).
  # exec (foreground) for the same reason as open_kterm — never background it.
  exec "$KTERM" -e "sh /mnt/us/homelab-ssh.sh" >/dev/null 2>&1
}

# ---------- dispatch ----------
case "${1:-toggle}" in
  book)    open_book ;;
  term|kterm) open_kterm ;;
  homelab|ssh) open_homelab ;;
  cur)     latest_book ;;
  relearn) rm -f "$CACHE"; info="$(latest_book)"; ASIN="${info%%|*}"; rest="${info#*|}"; TYPE="${rest%%|*}"; learn_open "$ASIN" "$TYPE" ;;
  toggle)  if is_reader; then open_kterm; else open_book; fi ;;
  *)       echo "usage: jump.sh [book|term|homelab|cur|relearn]  (no arg = toggle)";;
esac
