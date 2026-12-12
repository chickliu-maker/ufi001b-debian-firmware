@echo off
rem UFI001B EDL flashing path (Windows): install lk1st via EDL, then fastboot.
rem Needs bkerler/edl + 9008 driver + platform-tools. Run EDL备份.bat first;
rem NV backups must exist in work\ as <name>-current.bin.
setlocal EnableExtensions EnableDelayedExpansion
cd /d "%~dp0.."
chcp 936 >nul
set "FASTBOOT=%~dp0..\platform-tools\fastboot.exe"
where edl >nul 2>nul || (echo 未找到 edl：请先 pip install edl 并装好 9008 驱动 & pause & exit /b 1)
for %%f in (bin\aboot.mbn bin\hyp.mbn bin\rpm.mbn bin\sbl1.mbn bin\tz.mbn bin\gpt_both0.bin boot.bin rootfs.bin) do (
    if not exist "%%f" (echo 缺少 %%f & pause & exit /b 1)
)
for %%f in (fsc fsg modem modemst1 modemst2 persist sec) do (
    if not exist "work\%%f-current.bin" (echo 缺少 NV 备份 work\%%f-current.bin，请先运行 EDL备份.bat & pause & exit /b 1)
)
echo == EDL：刷入 lk1st aboot ==
edl w aboot "bin\aboot.mbn" || (echo EDL 刷 aboot 失败 & pause & exit /b 1)
edl e boot || (echo EDL 擦 boot 失败 & pause & exit /b 1)
edl reset || (echo EDL reset 失败 & pause & exit /b 1)
echo 等待 fastboot 设备...
set "SERIAL="
for /l %%n in (1,1,30) do (
  for /f "tokens=1" %%a in ('"%FASTBOOT%" devices') do if not defined SERIAL set "SERIAL=%%a"
  if defined SERIAL goto gotfb
  timeout /t 2 /nobreak >nul
)
echo 未发现 fastboot 设备
pause
exit /b 1
:gotfb
"%FASTBOOT%" -s "!SERIAL!" flash partition "bin\gpt_both0.bin" || goto fail
"%FASTBOOT%" -s "!SERIAL!" flash aboot "bin\aboot.mbn" || goto fail
"%FASTBOOT%" -s "!SERIAL!" flash hyp "bin\hyp.mbn" || goto fail
"%FASTBOOT%" -s "!SERIAL!" flash rpm "bin\rpm.mbn" || goto fail
"%FASTBOOT%" -s "!SERIAL!" flash sbl1 "bin\sbl1.mbn" || goto fail
"%FASTBOOT%" -s "!SERIAL!" flash tz "bin\tz.mbn" || goto fail
for %%f in (fsc fsg modem modemst1 modemst2 persist sec) do (
    "%FASTBOOT%" -s "!SERIAL!" flash %%f "work\%%f-current.bin" || goto fail
)
"%FASTBOOT%" -s "!SERIAL!" flash boot "boot.bin" || goto fail
"%FASTBOOT%" -s "!SERIAL!" -S 64M flash rootfs "rootfs.bin" || goto fail
"%FASTBOOT%" -s "!SERIAL!" reboot
echo 完成。首次开机约 1-2 分钟，之后 ssh root@192.168.68.1
pause
exit /b 0
:fail
echo 刷写失败，脚本已停止。保持连接检查输出；EDL 可重跑本脚本或 edl wf work\orig_fw.bin 全盘恢复。
pause
exit /b 1
