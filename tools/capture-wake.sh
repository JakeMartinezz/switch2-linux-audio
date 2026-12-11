#!/usr/bin/env bash
# Capture the BLE wake advertisement of a Joy-Con 2 and print the values switch-wake needs.
#
#   sudo tools/capture-wake.sh [seconds]
#
# 1. Put the Switch 2 to sleep, with a Joy-Con detached from it.
# 2. Run this script and press a button on the detached Joy-Con while it scans.
#    (The console wakes up, as usual.)
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
SECS=${1:-40}
SNOOP=$(mktemp --suffix=.snoop)
trap 'rm -f "$SNOOP"' EXIT

btmon -w "$SNOOP" >/dev/null 2>&1 &
MON=$!
echo "Scanning for ${SECS}s - press a button on the detached Joy-Con now..."
bluetoothctl --timeout "$SECS" scan le >/dev/null
kill $MON; sleep 1

# Advertising reports carrying Nintendo manufacturer data with the wake flag (0x81).
# Payload: 02 01 06 1b ff 53 05 01 00 03 7e 05 <pid lo> <pid hi> 00 01 81 <console addr reversed> 0f ...
btmon -r "$SNOOP" 2>/dev/null | awk '
  /^ +Address: /           { addr = $2 }   # advertiser address of the HCI report
  /^ +02 01 06 1b ff 53 05/ { # btmon prints 16 hex bytes per line, then an ASCII column
                              n = 0; for (i = 1; i <= 16; i++) b[++n] = $i
                              getline; for (i = 1; i <= 15; i++) b[++n] = $i
                              if (b[17] == "81") {
                                printf "JOYCON_ADDR=%s\n", addr
                                printf "JOYCON_PID=%s%s\n", toupper(b[14]), toupper(b[13])
                                printf "SWITCH_LE_ADDR=%s:%s:%s:%s:%s:%s\n", toupper(b[23]), toupper(b[22]), toupper(b[21]), toupper(b[20]), toupper(b[19]), toupper(b[18])
                                exit
                              } }' > /tmp/switch2-wake.found || true

if [ -s /tmp/switch2-wake.found ]; then
  echo "Found. Put these lines in /etc/switch2-bt.conf:"
  echo
  cat /tmp/switch2-wake.found
else
  echo "No Joy-Con 2 wake advertisement seen. Was the console asleep and the Joy-Con detached?"
  exit 1
fi
rm -f /tmp/switch2-wake.found
