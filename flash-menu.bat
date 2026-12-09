@echo off
rem UFI001B Debian pure adb/fastboot flashing tool (Windows)
rem Flow: stock Android --adb--> fastboot --flash lk1st aboot--> reboot
rem       --> lk1st fastboot --oem dump NV backup--> flash GPT/boot chain
rem       --> restore NV --> flash boot+rootfs.
rem If the stock fastboot refuses to flash aboot, this script stops before
rem erasing anything; use the EDL scripts (backup.bat + flash.bat) instead.
setlocal EnableExtensions EnableDelayedExpansion
cd /d "%~dp0"
chcp 936 >nul
color 4f
mode con cols=100 lines=34
set "ROOT=%~dp0"
set "PT=%ROOT%platform-tools"
set "ADB=%PT%\adb.exe"
set "FASTBOOT=%PT%\fastboot.exe"
set "BACKUP=%ROOT%backup"
set "CHUNK=8388608"

if not exist "%ADB%" call :get_tools
if not exist "%ADB%" (echo 找不到 platform-tools\adb.exe，自动下载失败，请手动下载 platform-tools 放到本目录 & pause & exit /b 1)
if not exist "%FASTBOOT%" (echo 找不到 platform-tools\fastboot.exe & pause & exit /b 1)

:menu
cls
echo ====================================================================================================
echo       UFI001B Debian 13 纯 adb/fastboot 刷机工具
echo      仅适用于 eMMC 版 MSM8916（丝印 UFI001B_MB_V01/V02 或 UFI001C）
echo ====================================================================================================
echo 1. 首次从原厂 Android 安装（adb 进 fastboot，自动备份 NV，重建 GPT，清除整盘数据）
echo 2. 已有 Debian：升级 boot + rootfs（清除 Linux rootfs，保留 NV）
echo 3. 只刷 boot（主版 / SIM 备选版二选一）
echo 4. 只刷 rootfs
echo 5. 只备份 NV 分区（需已在 lk1st fastboot 中）
echo 6. 只检查连接和文件
echo 7. fastboot continue
echo 0. 退出
echo.
choice /C 12345670 /N /M "请输入选项: "
set "OPT=!errorlevel!"
if "!OPT!"=="8" exit /b 0
if "!OPT!"=="7" (set "MODE=continue" & goto dispatch)
if "!OPT!"=="6" (set "MODE=check" & goto dispatch)
if "!OPT!"=="5" (set "MODE=backup" & goto dispatch)
if "!OPT!"=="4" (set "MODE=rootfs" & goto dispatch)
if "!OPT!"=="3" (set "MODE=boot" & call :choose_boot & if not defined BOOT goto menu)
if "!OPT!"=="2" (set "MODE=upgrade" & call :choose_boot & if not defined BOOT goto menu)
if "!OPT!"=="1" (set "MODE=install" & call :choose_boot & if not defined BOOT goto menu)
:dispatch
if /i "!MODE!"=="check" goto check
if /i "!MODE!"=="continue" goto continue_mode
if /i "!MODE!"=="install" goto install
if /i "!MODE!"=="upgrade" goto upgrade
if /i "!MODE!"=="boot" goto boot
if /i "!MODE!"=="rootfs" goto rootfs
if /i "!MODE!"=="backup" goto backup
exit /b 1

:get_tools
echo 未找到 platform-tools，正在从 Google 下载...
powershell -NoProfile -Command "Invoke-WebRequest 'https://dl.google.com/android/repository/platform-tools-latest-windows.zip' -OutFile '%ROOT%platform-tools.zip'; Expand-Archive -Force '%ROOT%platform-tools.zip' '%ROOT%'; Remove-Item '%ROOT%platform-tools.zip'"
exit /b 0

:choose_boot
set "BOOT="
echo.
echo 1. 主版 boot.bin（默认，物理 SIM）
echo 2. SIM 备选版 boot-alt.bin（主版刷完 SIM 不识别时用，需先解压 ufi001b-sim-alt.zip 到本目录）
choice /C 12 /N /M "选择 boot: "
if "!errorlevel!"=="2" (set "BOOT=%ROOT%boot-alt.bin") else (set "BOOT=%ROOT%boot.bin")
if not exist "!BOOT!" (echo 找不到 !BOOT! & set "BOOT=" & exit /b 1)
exit /b 0

:files
for %%F in (aboot.mbn hyp.mbn rpm.mbn sbl1.mbn tz.mbn gpt_both0.bin boot.bin rootfs.bin) do if not exist "%ROOT%%%F" (echo 缺少 %%F & exit /b 1)
exit /b 0

:confirm
echo.
echo 当前操作：!MODE!。确认板子是 eMMC 版 MSM8916，且已理解首次安装会清除整盘数据。
set "OK="
set /p "OK=输入 YES 继续，其他内容返回: "
if /i not "!OK!"=="YES" (echo 已取消 & goto menu)
exit /b 0

:adb_one
set "ADBID="
set "ADBCOUNT=0"
for /f "skip=1 tokens=1,2" %%a in ('"%ADB%" devices') do if "%%b"=="device" (set /a ADBCOUNT+=1 & set "ADBID=%%a")
if not "!ADBCOUNT!"=="1" (echo 需要唯一的 ADB device（原厂系统需开启 USB 调试） & exit /b 1)
exit /b 0

:waitfast
set "SERIAL="
for /l %%n in (1,1,30) do (
  for /f "tokens=1" %%a in ('"%FASTBOOT%" devices') do if not defined SERIAL set "SERIAL=%%a"
  if defined SERIAL exit /b 0
  timeout /t 1 /nobreak >nul
)
echo 30 秒内未发现 fastboot 设备
exit /b 1

:fb
"%FASTBOOT%" -s "!SERIAL!" %*
if errorlevel 1 (echo fastboot 命令失败：%* & exit /b 1)
exit /b 0

:dump_one
rem %1 = partition name; chunked oem dump (8MB) appended into backup\<name>.bin
set "PN=%~1"
set "OUT=%BACKUP%\%PN%.bin"
if exist "!OUT!" del /f /q "!OUT!"
set /a OFF=0
:dump_loop
"%FASTBOOT%" -s "!SERIAL!" oem dump %PN% !OFF! >nul 2>&1
if errorlevel 1 (
  if !OFF! GTR 0 goto dump_done
  echo oem dump %PN% 失败（当前 aboot 可能不支持 oem dump，请改用 EDL 脚本备份）
  exit /b 1
)
"%FASTBOOT%" -s "!SERIAL!" get_staged "%BACKUP%\_chunk.bin" >nul 2>&1 || (echo get_staged %PN% 失败 & exit /b 1)
for %%S in ("%BACKUP%\_chunk.bin") do set "CSZ=%%~zS"
if "!CSZ!"=="0" goto dump_done
copy /b "!OUT!"+"%BACKUP%\_chunk.bin" "!OUT!" >nul 2>&1 || copy /b "%BACKUP%\_chunk.bin" "!OUT!" >nul
set /a OFF+=!CSZ!
if !CSZ! LSS %CHUNK% goto dump_done
goto dump_loop
:dump_done
if exist "%BACKUP%\_chunk.bin" del /f /q "%BACKUP%\_chunk.bin"
if not exist "!OUT!" (echo %PN% 备份为空 & exit /b 1)
for %%S in ("!OUT!") do echo   %PN%.bin 已备份（%%~zS 字节）
exit /b 0

:dumpnv
if not exist "!BACKUP!" mkdir "!BACKUP!"
echo 正在用 oem dump 备份本机 NV 分区到 backup 目录...
for %%P in (fsc fsg modem modemst1 modemst2 persist sec) do (
  call :dump_one %%P || exit /b 1
)
echo NV 备份完成。backup 目录请另行保存一份，救砖与射频校准都在里面。
exit /b 0

:check
call :files || goto fail
call :adb_one
if errorlevel 1 echo 当前没有唯一 ADB 设备
"%FASTBOOT%" devices
echo 文件检查完成，未执行刷写。
pause
goto menu

:install
call :files || goto fail
call :confirm || goto menu
call :adb_one || goto fail
"%ADB%" -s "!ADBID!" reboot bootloader || goto fail
call :waitfast || goto fail
rem Stock fastboot must accept flashing aboot; nothing is erased before this.
echo 正在刷入 lk1st aboot（原厂 fastboot 若拒绝，脚本会在此停止，设备未被改动）...
call :fb flash aboot "%ROOT%aboot.mbn" || (echo 原厂 fastboot 拒绝刷 aboot，请改用 EDL 脚本 backup.bat + flash.bat & goto fail)
call :fb erase boot || goto fail
call :fb reboot || goto fail
call :waitfast || goto fail
call :dumpnv || goto fail
call :fb flash partition "%ROOT%gpt_both0.bin" || goto fail
call :fb flash aboot "%ROOT%aboot.mbn" || goto fail
call :fb flash hyp "%ROOT%hyp.mbn" || goto fail
call :fb flash rpm "%ROOT%rpm.mbn" || goto fail
call :fb flash sbl1 "%ROOT%sbl1.mbn" || goto fail
call :fb flash tz "%ROOT%tz.mbn" || goto fail
for %%P in (fsc fsg modem modemst1 modemst2 persist sec) do (
  call :fb flash %%P "%BACKUP%\%%P.bin" || goto fail
)
call :fb erase boot || goto fail
call :fb erase rootfs || goto fail
call :fb flash boot "!BOOT!" || goto fail
call :fb -S 64M flash rootfs "%ROOT%rootfs.bin" || goto fail
goto finish

:upgrade
call :files || goto fail
call :confirm || goto menu
call :waitfast || goto fail
call :fb erase boot || goto fail
call :fb erase rootfs || goto fail
call :fb flash boot "!BOOT!" || goto fail
call :fb -S 64M flash rootfs "%ROOT%rootfs.bin" || goto fail
goto finish

:boot
call :files || goto fail
call :confirm || goto menu
call :waitfast || goto fail
call :fb erase boot || goto fail
call :fb flash boot "!BOOT!" || goto fail
goto finish

:rootfs
call :files || goto fail
call :confirm || goto menu
call :waitfast || goto fail
call :fb erase rootfs || goto fail
call :fb -S 64M flash rootfs "%ROOT%rootfs.bin" || goto fail
goto finish

:backup
call :confirm || goto menu
call :waitfast || goto fail
call :dumpnv || goto fail
pause
goto menu

:continue_mode
call :waitfast || goto fail
call :fb continue || goto fail
goto finish

:finish
echo.
echo 写入完成并通过 fastboot 返回；现在重启设备。首次开机约 1-2 分钟，之后 ssh debian@192.168.42.1
call :fb reboot || goto fail
pause
goto menu

:fail
echo.
echo 操作失败，脚本已停止且没有自动重试。保持设备连接，检查输出后再处理；EDL 9008 始终可救砖。
pause
exit /b 1
