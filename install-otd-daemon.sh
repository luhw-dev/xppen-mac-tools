#!/bin/sh
# Runs OpenTabletDriver's daemon as a login agent, without its window.
#
#     ./install-otd-daemon.sh
#
# Controle XP-Pen drives the driver through OpenTabletDriver's console client, so the
# window is never needed — and with the window closed for good it can no longer write
# its stale in-memory settings over a calibration. Point OTD_APP at the installed
# OpenTabletDriver.app if it lives somewhere unusual.
set -eu

LABEL="local.xppen.otd-daemon"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/opentabletdriver-daemon.log"
REPO="$(cd "$(dirname "$0")" && pwd)"
SUFFIX="OpenTabletDriver.app/Contents/MacOS/OpenTabletDriver.Daemon"

find_daemon() {
    [ -n "${OTD_APP:-}" ] && { echo "$OTD_APP/Contents/MacOS/OpenTabletDriver.Daemon"; return; }
    for candidate in "/Applications/$SUFFIX" "$HOME/Applications/$SUFFIX" "$HOME/Applications"/*/"$SUFFIX"; do
        [ -x "$candidate" ] && { echo "$candidate"; return; }
    done
}

BIN="$(find_daemon || true)"
if [ -z "$BIN" ] || [ ! -x "$BIN" ]; then
    echo "OpenTabletDriver not found. Install it, or set OTD_APP to its .app." >&2
    exit 1
fi
echo "==> daemon: $BIN"

# The window spawns its own daemon; leaving both running means two drivers fighting
# over the tablet.
if pgrep -f "OpenTabletDriver.UX" >/dev/null 2>&1; then
    echo "==> closing the OpenTabletDriver window (its daemon would clash with this one)"
    pkill -f "OpenTabletDriver.UX" || true
    sleep 3
fi
pkill -f "OpenTabletDriver.Daemon" 2>/dev/null || true
sleep 1

mkdir -p "$(dirname "$LOG")" "$(dirname "$PLIST")"
sed -e "s#@BIN@#$BIN#" -e "s#@LOG@#$LOG#" \
    "$REPO/launchd/opentabletdriver-daemon.plist.template" > "$PLIST"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
sleep 5

if launchctl print "gui/$(id -u)/$LABEL" 2>/dev/null | grep -q "state = running"; then
    echo
    echo "OpenTabletDriver's daemon is running on its own."
    echo "  log: $LOG"
    echo
    echo "Next:"
    echo "  1. Check the pen moves the cursor. If it does not, add the daemon under"
    echo "     System Settings > Privacy & Security > Accessibility."
    echo "  2. Configure it from Controle XP-Pen — do not reopen the OpenTabletDriver window."
else
    echo "The agent did not stay running. See $LOG" >&2
    exit 1
fi
