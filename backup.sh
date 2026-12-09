#!/bin/sh
# UFI001B stock firmware backup (Linux/macOS host)
# Prereqs: bkerler/edl (edl), device in EDL 9008 mode.
# Run this BEFORE flashing. Backups are written next to this script.
set -e
cd "$(dirname "$0")"

command -v edl >/dev/null || { echo "edl not found: install bkerler/edl first (pip install edl)"; exit 1; }

echo "== Full eMMC backup (orig_fw.bin, ~4GB, takes a while) =="
edl rf orig_fw.bin

echo "== Radio partitions backup =="
for n in fsc fsg modem modemst1 modemst2 persist sec; do
    edl r "$n" "$n.bin"
done

echo "Done. Keep orig_fw.bin safe (brick recovery). Copy the 7 .bin files"
echo "into the firmware directory, then run flash.sh."
