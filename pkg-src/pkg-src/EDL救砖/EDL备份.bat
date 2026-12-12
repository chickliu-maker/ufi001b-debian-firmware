@echo off
rem UFI001B EDL full backup (Windows). Needs bkerler/edl (pip install edl)
rem and Qualcomm 9008 driver (Zadig WinUSB). Device must be in EDL 9008.
setlocal
cd /d "%~dp0.."
chcp 936 >nul
where edl >nul 2>nul || (echo 未找到 edl：请先 pip install edl 并装好 9008 驱动 & pause & exit /b 1)
if not exist "work" mkdir "work"
echo == 全盘备份 work\orig_fw.bin（约 4GB，耗时较长）==
edl rf "work\orig_fw.bin" || (echo 全盘备份失败 & pause & exit /b 1)
echo == 单独备份 NV 分区到 work ==
for %%n in (fsc fsg modem modemst1 modemst2 persist sec) do (
    edl r %%n "work\%%n-current.bin" || (echo %%n 备份失败 & pause & exit /b 1)
)
echo 备份完成。orig_fw.bin 是救砖全盘镜像，请另行保存一份。
pause
