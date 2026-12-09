@echo off
rem UFI001B stock firmware backup (Windows host)
rem Prereqs: bkerler/edl installed (pip install edl), Qualcomm 9008 driver
rem (Zadig WinUSB), device in EDL 9008 mode.
rem Run this BEFORE flashing. Backups are written next to this script.
setlocal
cd /d "%~dp0"

where edl >nul 2>nul || (echo edl not found: install bkerler/edl first ^(pip install edl^) & exit /b 1)

echo == Full eMMC backup (orig_fw.bin, ~4GB, takes a while) ==
edl rf orig_fw.bin || exit /b 1

echo == Radio partitions backup ==
for %%n in (fsc fsg modem modemst1 modemst2 persist sec) do (
    edl r %%n %%n.bin || exit /b 1
)

echo Done. Keep orig_fw.bin safe (brick recovery). Copy the 7 .bin files
echo into the firmware folder, then run flash.bat.
pause
