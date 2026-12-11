#!/bin/sh
# Install the last j-build.sh result into ~/Applications and restart it.
# Waits for the old MTMR to exit (up to 10 s) before copying, so `open` starts the new one
# instead of handing the request to a copy that is still shutting down.
set -e
cd "$(dirname "$0")"
. ./.j-local
APP="$DERIVED/Build/Products/Release/MTMR.app"
DEST="$HOME/Applications/MTMR.app"
[ -d "$APP" ] || { echo "no build at $APP; run ./j-build.sh first"; exit 1; }
pkill -x MTMR 2>/dev/null || true
i=0; while pgrep -x MTMR >/dev/null; do i=$((i+1)); [ $i -gt 50 ] && { echo "MTMR did not exit"; exit 1; }; sleep 0.2; done
rm -rf "$DEST"
ditto "$APP" "$DEST"
open "$DEST"
i=0; until pgrep -x MTMR >/dev/null; do i=$((i+1)); [ $i -gt 50 ] && { echo "MTMR did not start"; exit 1; }; sleep 0.2; done
echo "MTMR-J running from $DEST"
