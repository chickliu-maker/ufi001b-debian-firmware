#!/bin/sh
# UFI001B Debian pure adb/fastboot flashing tool (Linux/macOS)
# Flow: stock Android --adb--> fastboot --flash lk1st aboot--> reboot
#       --> lk1st fastboot --oem dump NV backup--> flash GPT/boot chain
#       --> restore NV --> flash boot+rootfs.
# If the stock fastboot refuses to flash aboot, this script stops before
# erasing anything; use the EDL scripts (backup.sh + flash.sh) instead.
# Prereqs: adb + fastboot (Android platform-tools) in PATH.
set -u
cd "$(dirname "$0")"
ROOT=$(pwd)
BACKUP="$ROOT/work"
CHUNK=8388608

command -v adb >/dev/null || { echo "adb not found (install Android platform-tools)"; exit 1; }
command -v fastboot >/dev/null || { echo "fastboot not found (install Android platform-tools)"; exit 1; }

fb() { fastboot -s "$SERIAL" "$@" || { echo "fastboot failed: $*"; exit 1; }; }

waitfast() {
    SERIAL=""
    i=0
    while [ $i -lt 30 ]; do
        SERIAL=$(fastboot devices | awk 'NR==1{print $1}')
        [ -n "$SERIAL" ] && return 0
        i=$((i+1)); sleep 1
    done
    echo "no fastboot device within 30s"; exit 1
}

files() {
    for f in bin/aboot.mbn bin/hyp.mbn bin/rpm.mbn bin/sbl1.mbn bin/tz.mbn bin/gpt_both0.bin boot.bin boot-alt.bin rootfs.bin; do
        [ -f "$ROOT/$f" ] || { echo "missing $f"; exit 1; }
    done
}

confirm() {
    echo "Operation: $MODE. Board must be eMMC MSM8916; first install wipes the whole disk."
    printf "Type YES to continue: "
    read OK
    [ "$OK" = "YES" ] || { echo cancelled; exit 0; }
}

choose_boot() {
    echo "1. boot.bin (default, physical SIM)"
    echo "2. boot-alt.bin (SIM polarity alt; unzip ufi001b-sim-alt.zip here first)"
    printf "Choose boot [1]: "
    read C
    if [ "$C" = "2" ]; then BOOT="$ROOT/boot-alt.bin"; else BOOT="$ROOT/boot.bin"; fi
    [ -f "$BOOT" ] || { echo "not found: $BOOT"; exit 1; }
}

dump_one() {
    PN=$1
    OUT="$BACKUP/$PN-current.bin"
    rm -f "$OUT"
    OFF=0
    while :; do
        if ! fastboot -s "$SERIAL" oem dump "$PN" "$OFF" >/dev/null 2>&1; then
            [ "$OFF" -gt 0 ] && break
            echo "oem dump $PN failed (aboot may lack oem dump; use EDL救砖 scripts)"
            exit 1
        fi
        fastboot -s "$SERIAL" get_staged "$BACKUP/_chunk.bin" >/dev/null 2>&1 || { echo "get_staged $PN failed"; exit 1; }
        CSZ=$(stat -c%s "$BACKUP/_chunk.bin" 2>/dev/null || stat -f%z "$BACKUP/_chunk.bin")
        [ "$CSZ" = "0" ] && break
        cat "$BACKUP/_chunk.bin" >> "$OUT"
        OFF=$((OFF + CSZ))
        [ "$CSZ" -lt "$CHUNK" ] && break
    done
    rm -f "$BACKUP/_chunk.bin"
    [ -s "$OUT" ] || { echo "$PN backup empty"; exit 1; }
    echo "  $PN-current.bin backed up ($(stat -c%s "$OUT" 2>/dev/null || stat -f%z "$OUT") bytes)"
}

dumpnv() {
    mkdir -p "$BACKUP"
    echo "Backing up NV partitions via oem dump into work/ ..."
    for p in fsc fsg modem modemst1 modemst2 persist sec; do dump_one "$p"; done
    echo "NV backup done. Keep a copy of work/ somewhere safe."
}

finish() {
    echo "Done. Rebooting; first boot takes 1-2 min, then: ssh root@192.168.68.1"
    fb reboot
}

echo "=== UFI001B Debian 13 adb/fastboot flashing tool ==="
echo "1. First install from stock Android (adb -> fastboot, auto NV backup, rebuild GPT, wipes disk)"
echo "2. Upgrade boot + rootfs (existing Debian, keeps NV)"
echo "3. Flash boot only (main / SIM-alt)"
echo "4. Flash rootfs only"
echo "5. Back up NV partitions only (needs lk1st fastboot)"
echo "6. Check connection and files only"
echo "7. fastboot continue"
echo "0. Exit"
printf "Choose: "
read OPT

case "$OPT" in
1)
    MODE=install; files; choose_boot; confirm
    ADBID=$(adb devices | awk '$2=="device"{print $1}')
    [ -n "$ADBID" ] || { echo "no ADB device (enable USB debugging on stock Android)"; exit 1; }
    adb -s "$ADBID" reboot bootloader || exit 1
    waitfast
    echo "Flashing lk1st aboot (if stock fastboot refuses, script stops; device untouched)..."
    fastboot -s "$SERIAL" flash aboot "$ROOT/bin/aboot.mbn" || { echo "stock fastboot refused aboot; use EDL救砖 scripts + flash.sh"; exit 1; }
    fb erase boot
    fb reboot
    waitfast
    dumpnv
    fb flash partition "$ROOT/bin/gpt_both0.bin"
    fb flash aboot "$ROOT/bin/aboot.mbn"
    fb flash hyp "$ROOT/bin/hyp.mbn"
    fb flash rpm "$ROOT/bin/rpm.mbn"
    fb flash sbl1 "$ROOT/bin/sbl1.mbn"
    fb flash tz "$ROOT/bin/tz.mbn"
    for p in fsc fsg modem modemst1 modemst2 persist sec; do fb flash "$p" "$BACKUP/$p-current.bin"; done
    fb erase boot
    fb erase rootfs
    fb flash boot "$BOOT"
    fb -S 32M flash rootfs "$ROOT/rootfs.bin"
    finish
    ;;
2)
    MODE=upgrade; files; choose_boot; confirm; waitfast
    fb erase boot; fb erase rootfs
    fb flash boot "$BOOT"
    fb -S 32M flash rootfs "$ROOT/rootfs.bin"
    finish
    ;;
3)
    MODE=boot; files; choose_boot; confirm; waitfast
    fb erase boot
    fb flash boot "$BOOT"
    finish
    ;;
4)
    MODE=rootfs; files; confirm; waitfast
    fb erase rootfs
    fb -S 32M flash rootfs "$ROOT/rootfs.bin"
    finish
    ;;
5)
    MODE=backup; confirm; waitfast; dumpnv
    ;;
6)
    files
    adb devices
    fastboot devices
    echo "File check done; nothing flashed."
    ;;
7)
    waitfast; fb continue; finish
    ;;
0) exit 0 ;;
*) echo "invalid choice"; exit 1 ;;
esac
