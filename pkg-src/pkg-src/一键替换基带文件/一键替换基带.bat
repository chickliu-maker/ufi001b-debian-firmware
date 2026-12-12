@echo off
setlocal EnableExtensions EnableDelayedExpansion
cd /d "%~dp0"
chcp 936 >nul
color 1f
echo ====================================================================================================
echo       通过 fastboot 替换 modem 基带分区（先备份当前基带到 work 目录）
echo      本固件基带在 modem 分区内、开机时加载；WLAN 校准在 persist 分区，本脚本不动 persist
echo ====================================================================================================
set "ROOT=%~dp0.."
set "FASTBOOT=%ROOT%\platform-tools\fastboot.exe"
set "WORK=%ROOT%\work"
set "CHUNK=8388608"
if not exist "%FASTBOOT%" (echo 找不到 platform-tools\fastboot.exe & pause & exit /b 1)
if not exist "%~dp0modem.bin" (echo 本文件夹里没有 modem.bin。请把要刷入的 MSM8916 modem 分区镜像命名为 modem.bin 放到本文件夹再运行。 & pause & exit /b 1)
set "SERIAL="
for /l %%n in (1,1,30) do (
  for /f "tokens=1" %%a in ('"%FASTBOOT%" devices') do if not defined SERIAL set "SERIAL=%%a"
  if defined SERIAL goto gotfb
  timeout /t 1 /nobreak >nul
)
echo 30 秒内未发现 fastboot 设备（请先让设备进入 lk1st fastboot）
pause
exit /b 1
:gotfb
echo 正在备份当前 modem 分区到 work\modem-backup.bin ...
if not exist "!WORK!" mkdir "!WORK!"
set "OUT=%WORK%\modem-backup.bin"
if exist "!OUT!" del /f /q "!OUT!"
set /a OFF=0
:dump_loop
"%FASTBOOT%" -s "!SERIAL!" oem dump modem !OFF! >nul 2>&1
if errorlevel 1 (
  if !OFF! GTR 0 goto dump_done
  echo oem dump modem 失败，未刷入任何文件。
  pause
  exit /b 1
)
"%FASTBOOT%" -s "!SERIAL!" get_staged "%WORK%\_chunk.bin" >nul 2>&1 || (echo get_staged 失败，未刷入。 & pause & exit /b 1)
for %%S in ("%WORK%\_chunk.bin") do set "CSZ=%%~zS"
if "!CSZ!"=="0" goto dump_done
copy /b "!OUT!"+"%WORK%\_chunk.bin" "!OUT!" >nul 2>&1 || copy /b "%WORK%\_chunk.bin" "!OUT!" >nul
set /a OFF+=!CSZ!
if !CSZ! LSS %CHUNK% goto dump_done
goto dump_loop
:dump_done
if exist "%WORK%\_chunk.bin" del /f /q "%WORK%\_chunk.bin"
if not exist "!OUT!" (echo 当前 modem 备份为空，未刷入。 & pause & exit /b 1)
for %%S in ("!OUT!") do echo 当前基带已备份（%%~zS 字节）。
echo 正在刷入新 modem.bin ...
"%FASTBOOT%" -s "!SERIAL!" flash modem "%~dp0modem.bin"
if errorlevel 1 (echo 刷入失败。原基带备份在 work\modem-backup.bin，可用 fastboot flash modem 恢复。 & pause & exit /b 1)
echo 基带已替换。重启后用 mmcli -m 0 检查注册状态。
choice /C YN /N /M "重启设备？(Y/N): "
if errorlevel 2 (pause & exit /b 0)
"%FASTBOOT%" -s "!SERIAL!" reboot
pause
