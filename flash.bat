@echo off
rem UFI001B Debian firmware flasher (Windows host)
rem Prereqs:
rem   - bkerler/edl installed (pip install edl) and Qualcomm 9008 driver
rem     (Zadig WinUSB) so `edl` can see the device
rem   - fastboot (Android platform-tools) in PATH or in this folder
rem   - device in EDL 9008 mode
rem   - your backed-up radio partitions in this folder:
rem     fsc.bin fsg.bin modem.bin modemst1.bin modemst2.bin persist.bin sec.bin
rem     (run backup.bat first if you have not backed up yet)
setlocal
cd /d "%~dp0"

for %%f in (aboot.mbn hyp.mbn rpm.mbn sbl1.mbn tz.mbn gpt_both0.bin boot.bin rootfs.bin) do (
    if not exist "%%f" (echo missing firmware file: %%f & exit /b 1)
)
for %%f in (fsc.bin fsg.bin modem.bin modemst1.bin modemst2.bin persist.bin sec.bin) do (
    if not exist "%%f" (echo missing radio backup: %%f - run backup.bat first & exit /b 1)
)

echo == EDL: install lk1st as aboot ==
edl w aboot aboot.mbn || exit /b 1
edl e boot || exit /b 1
edl reset || exit /b 1

echo Waiting for fastboot device...
set /a tries=0
:waitfb
fastboot devices | findstr /r "." >nul && goto gotfb
set /a tries+=1
if %tries% GEQ 30 (echo fastboot device not found & exit /b 1)
timeout /t 2 /nobreak >nul
goto waitfb
:gotfb
fastboot devices

echo == fastboot: GPT + boot chain ==
fastboot flash partition gpt_both0.bin || exit /b 1
fastboot flash aboot aboot.mbn || exit /b 1
fastboot flash hyp hyp.mbn || exit /b 1
fastboot flash rpm rpm.mbn || exit /b 1
fastboot flash sbl1 sbl1.mbn || exit /b 1
fastboot flash tz tz.mbn || exit /b 1

echo == fastboot: boot + rootfs (takes a while) ==
fastboot flash boot boot.bin || exit /b 1
fastboot flash rootfs rootfs.bin || exit /b 1

echo == fastboot: restore stock radio partitions ==
fastboot flash fsc fsc.bin || exit /b 1
fastboot flash fsg fsg.bin || exit /b 1
fastboot flash modem modem.bin || exit /b 1
fastboot flash modemst1 modemst1.bin || exit /b 1
fastboot flash modemst2 modemst2.bin || exit /b 1
fastboot flash persist persist.bin || exit /b 1
fastboot flash sec sec.bin || exit /b 1

echo == reboot ==
fastboot reboot
echo Done. First boot takes 1-2 min. Then: ssh debian@192.168.42.1 (password ufi001b)
pause
