#!/bin/sh
# UFI001B Debian firmware flasher (Linux/macOS host)
# Prereqs: bkerler/edl (edl), Android fastboot, device in EDL 9008 mode,
# and your backed-up radio partitions in this directory:
#   fsc.bin fsg.bin modem.bin modemst1.bin modemst2.bin persist.bin sec.bin
set -e
cd "$(dirname "$0")"

for f in aboot.mbn hyp.mbn rpm.mbn sbl1.mbn tz.mbn gpt_both0.bin boot.bin rootfs.bin; do
    [ -f "$f" ] || { echo "missing firmware file: $f"; exit 1; }
done
for f in fsc.bin fsg.bin modem.bin modemst1.bin modemst2.bin persist.bin sec.bin; do
    [ -f "$f" ] || { echo "missing radio backup: $f (back up stock partitions first, see guide)"; exit 1; }
done

echo "== EDL: install lk1st as aboot =="
edl w aboot aboot.mbn
edl e boot
edl reset

echo "Waiting for fastboot device..."
for i in $(seq 1 30); do
    if fastboot devices | grep -q .; then break; fi
    sleep 2
done
fastboot devices

echo "== fastboot: GPT + boot chain =="
fastboot flash partition gpt_both0.bin
fastboot flash aboot aboot.mbn
fastboot flash hyp hyp.mbn
fastboot flash rpm rpm.mbn
fastboot flash sbl1 sbl1.mbn
fastboot flash tz tz.mbn

echo "== fastboot: boot + rootfs (takes a while) =="
fastboot flash boot boot.bin
fastboot flash rootfs rootfs.bin

echo "== fastboot: restore stock radio partitions =="
fastboot flash fsc fsc.bin
fastboot flash fsg fsg.bin
fastboot flash modem modem.bin
fastboot flash modemst1 modemst1.bin
fastboot flash modemst2 modemst2.bin
fastboot flash persist persist.bin
fastboot flash sec sec.bin

echo "== reboot =="
fastboot reboot
echo "Done. First boot takes 1-2 min. Then: ssh debian@192.168.42.1 (password ufi001b)"
