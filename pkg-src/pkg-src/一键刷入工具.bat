@echo off
setlocal EnableExtensions EnableDelayedExpansion
cd /d "%~dp0"
chcp 936 >nul
color 4f
mode con cols=100 lines=36
set "ROOT=%~dp0"
set "ADB=%ROOT%platform-tools\adb.exe"
set "FASTBOOT=%ROOT%platform-tools\fastboot.exe"
set "WORK=%ROOT%work"
set "LOG=%WORK%\flash-log.txt"
set "CHUNK=8388608"
if not exist "%WORK%" mkdir "%WORK%"
if not exist "%ADB%" (echo 找不到 platform-tools\adb.exe，请确认压缩包完整解压 & pause & exit /b 1)
if not exist "%FASTBOOT%" (echo 找不到 platform-tools\fastboot.exe，请确认压缩包完整解压 & pause & exit /b 1)
if /i "%~1"=="boot" (set "MODE=boot" & goto dispatch)
if /i "%~1"=="rootfs" (set "MODE=rootfs" & goto dispatch)
if /i "%~1"=="aboot" (set "MODE=aboot" & goto dispatch)
:menu
cls
echo ====================================================================================================
echo       UFI001B Debian 13 / Linux 7.0 纯 fastboot 刷机工具
echo      仅适用于 eMMC 版 MSM8916（丝印 UFI001B_MB_V01/V02 或 UFI001C）
echo      全程日志写入 work\flash-log.txt，出问题请把该文件发给维护者
echo ====================================================================================================
echo 1. 首次从原厂 Android 安装（重建 GPT，清除整盘数据）
echo 2. 已有 Debian：升级 boot + rootfs（清除 Linux rootfs，保留 NV）
echo 3. 只刷 boot（主版 / SIM 备选版二选一）
echo 4. 只刷 rootfs
echo 5. 更新 aboot（lk1st，保留系统数据）
echo 6. 只备份 NV 分区到 work 目录
echo 7. 只检查连接和文件
echo 8. fastboot continue
echo 0. 退出
echo.
choice /C 123456780 /N /M "请输入选项: "
set "OPT=!errorlevel!"
if "!OPT!"=="9" exit /b 0
if "!OPT!"=="8" (set "MODE=continue" & goto dispatch)
if "!OPT!"=="7" (set "MODE=check" & goto dispatch)
if "!OPT!"=="6" (set "MODE=backup" & goto dispatch)
if "!OPT!"=="5" (set "MODE=aboot" & goto dispatch)
if "!OPT!"=="4" (set "MODE=rootfs" & goto dispatch)
if "!OPT!"=="3" (set "MODE=boot" & goto dispatch)
if "!OPT!"=="2" (set "MODE=upgrade" & goto dispatch)
if "!OPT!"=="1" (set "MODE=install" & goto dispatch)
:dispatch
call :log "==== 开始操作 MODE=!MODE! ===="
if /i "!MODE!"=="check" goto check
if /i "!MODE!"=="continue" goto continue_mode
if /i "!MODE!"=="install" goto install
if /i "!MODE!"=="upgrade" goto upgrade
if /i "!MODE!"=="boot" goto boot
if /i "!MODE!"=="rootfs" goto rootfs
if /i "!MODE!"=="aboot" goto aboot
if /i "!MODE!"=="backup" goto backup
echo 未知操作模式。
pause
exit /b 1
:log
echo [%date% %time%] %~1>>"%LOG%"
exit /b 0
:choose_boot
set "BOOT="
echo.
echo 1. 主版 boot.bin（默认，物理 SIM）
echo 2. SIM 备选版 boot-alt.bin（主版刷完 SIM 不识别时用）
choice /C 12 /N /M "选择 boot: "
if "!errorlevel!"=="2" (set "BOOT=%ROOT%boot-alt.bin") else (set "BOOT=%ROOT%boot.bin")
if not exist "!BOOT!" (echo 找不到选定 boot 文件 & exit /b 1)
call :log "选择 boot: !BOOT!"
exit /b 0
:files
for %%F in (bin\gpt_both0.bin bin\sbl1.mbn bin\rpm.mbn bin\tz.mbn bin\hyp.mbn bin\aboot.mbn boot.bin boot-alt.bin rootfs.bin) do (
  if not exist "%ROOT%%%F" (echo 缺少 %%F，请确认压缩包完整解压 & exit /b 1)
  for %%S in ("%ROOT%%%F") do if "%%~zS"=="0" (echo %%F 大小为 0，文件损坏 & exit /b 1)
)
for %%S in ("%ROOT%boot.bin") do echo   boot.bin %%~zS 字节
for %%S in ("%ROOT%rootfs.bin") do echo   rootfs.bin %%~zS 字节
exit /b 0
:confirm
echo.
echo 当前操作：!MODE!
echo 确认板子是 eMMC 版 MSM8916（丝印 UFI001B_MB_V01/V02 或 UFI001C）；
echo 首次安装会清除整盘数据；刷写过程中不要拔线、不要断电。
set "OK="
set /p "OK=输入 YES 继续，其他内容返回: "
if /i not "!OK!"=="YES" (echo 已取消 & goto menu)
exit /b 0
:adb_one
set "ADBID="
set "ADBCOUNT=0"
for /f "skip=1 tokens=1,2" %%a in ('"%ADB%" devices') do if "%%b"=="device" (set /a ADBCOUNT+=1 & set "ADBID=%%a")
if not "!ADBCOUNT!"=="1" (
  echo 需要唯一的 ADB device。排查：原厂系统开启 USB 调试、手机/电脑上允许调试授权、
  echo 换数据线或 USB 口、只连接一台设备。当前 adb devices 输出：
  "%ADB%" devices
  exit /b 1
)
echo ADB 设备：!ADBID!
call :log "ADB 设备 !ADBID!"
exit /b 0
:waitfast
set "SERIAL="
echo 等待 fastboot 设备（最长 60 秒）...
for /l %%n in (1,1,60) do (
  for /f "tokens=1" %%a in ('"%FASTBOOT%" devices') do if not defined SERIAL set "SERIAL=%%a"
  if defined SERIAL (
    echo fastboot 设备：!SERIAL!
    call :log "fastboot 设备 !SERIAL!"
    exit /b 0
  )
  if %%n==15 echo   仍在等待…确认设备已进 fastboot、驱动已装（设备管理器无黄色感叹号）
  if %%n==35 echo   仍在等待…换数据线/USB 口，避免集线器；设备无反应可长按复位键重试
  timeout /t 1 /nobreak >nul
)
echo 60 秒内未发现 fastboot 设备
call :log "等待 fastboot 超时"
exit /b 1
:fb
call :log "fastboot %*"
"%FASTBOOT%" -s "!SERIAL!" %*
if errorlevel 1 (echo fastboot 命令失败：%* & call :log "失败: fastboot %*" & exit /b 1)
exit /b 0
:flash_rootfs
echo.
echo 正在写入 rootfs（镜像约 1.28GB，eMMC 写入预计 2-4 分钟）；
echo 最后一块包含零填充，停顿较久属正常现象，不要拔线、不要断电、不要关窗口。
echo 开始时间 %time%
call :log "开始写入 rootfs"
call :fb -S 32M flash rootfs "%ROOT%rootfs.bin" || exit /b 1
echo rootfs 写入完成，结束时间 %time%
call :log "rootfs 写入完成"
exit /b 0
:dump_one
set "PN=%~1"
set "OUT=%WORK%\%PN%-current.bin"
if exist "!OUT!" del /f /q "!OUT!"
set /a OFF=0
:dump_loop
"%FASTBOOT%" -s "!SERIAL!" oem dump %PN% !OFF! >nul 2>&1
if errorlevel 1 (
  if !OFF! GTR 0 goto dump_done
  echo oem dump %PN% 失败（当前 aboot 可能不支持 oem dump，请改用 EDL救砖 文件夹里的脚本备份）
  exit /b 1
)
"%FASTBOOT%" -s "!SERIAL!" get_staged "%WORK%\_chunk.bin" >nul 2>&1 || (echo get_staged %PN% 失败 & exit /b 1)
for %%S in ("%WORK%\_chunk.bin") do set "CSZ=%%~zS"
if "!CSZ!"=="0" goto dump_done
copy /b "!OUT!"+"%WORK%\_chunk.bin" "!OUT!" >nul 2>&1 || copy /b "%WORK%\_chunk.bin" "!OUT!" >nul
set /a OFF+=!CSZ!
if !CSZ! LSS %CHUNK% goto dump_done
goto dump_loop
:dump_done
if exist "%WORK%\_chunk.bin" del /f /q "%WORK%\_chunk.bin"
if not exist "!OUT!" (echo %PN% 备份为空，已中止 & exit /b 1)
for %%S in ("!OUT!") do (
  if "%%~zS"=="0" (echo %PN% 备份为 0 字节，已中止 & exit /b 1)
  echo   %PN%-current.bin 已备份（%%~zS 字节）
  call :log "NV 备份 %PN% %%~zS 字节"
)
exit /b 0
:dumpnv
if not exist "!WORK!" mkdir "!WORK!"
echo 正在读取本机 fsc、fsg、modem、modemst1、modemst2、persist、sec；不会使用包内同名副本。
for %%P in (fsc fsg modem modemst1 modemst2 persist sec) do (
  call :dump_one %%P || exit /b 1
)
echo 本机 NV 已保存到 work 目录，请另行保存一份（丢失将无法恢复 IMEI 与射频校准）。
exit /b 0
:check
call :files || goto fail
call :adb_one
if errorlevel 1 echo 当前没有唯一 ADB 设备
"%FASTBOOT%" devices
for /f "tokens=1" %%a in ('"%FASTBOOT%" devices') do (
  echo --- fastboot getvar ---
  "%FASTBOOT%" -s %%a getvar product 2>&1 | findstr /i "product"
  "%FASTBOOT%" -s %%a getvar version-bootloader 2>&1 | findstr /i "version-bootloader"
  "%FASTBOOT%" -s %%a getvar max-download-size 2>&1 | findstr /i "max-download-size"
)
echo 文件检查完成，未执行刷写。
pause
goto menu
:install
call :files || goto fail
call :choose_boot || goto menu
call :confirm || goto menu
call :adb_one || goto fail
"%ADB%" -s "!ADBID!" reboot bootloader || goto fail
call :waitfast || goto fail
rem Stock fastboot must accept flashing aboot; nothing is erased before this.
echo 正在刷入 lk1st aboot（原厂 fastboot 若拒绝，脚本会在此停止，设备未被改动）...
call :fb flash aboot "%ROOT%bin\aboot.mbn" || (echo 原厂 fastboot 拒绝刷 aboot，请改用 EDL救砖 文件夹里的脚本 & goto fail)
call :fb erase boot || goto fail
call :fb reboot || goto fail
call :waitfast || goto fail
call :dumpnv || goto fail
echo NV 备份完成，开始重建分区表并刷入引导链...
call :fb flash partition "%ROOT%bin\gpt_both0.bin" || goto fail
call :fb flash sbl1 "%ROOT%bin\sbl1.mbn" || goto fail
call :fb flash rpm "%ROOT%bin\rpm.mbn" || goto fail
call :fb flash tz "%ROOT%bin\tz.mbn" || goto fail
call :fb flash hyp "%ROOT%bin\hyp.mbn" || goto fail
call :fb flash aboot "%ROOT%bin\aboot.mbn" || goto fail
echo 回刷本机 NV 分区...
for %%P in (fsc fsg modem modemst1 modemst2 persist sec) do (
  call :fb flash %%P "%WORK%\%%P-current.bin" || goto fail
)
call :fb erase boot || goto fail
call :fb erase rootfs || goto fail
call :fb flash boot "!BOOT!" || goto fail
call :flash_rootfs || goto fail
goto finish
:upgrade
call :files || goto fail
call :choose_boot || goto menu
call :confirm || goto menu
call :waitfast || goto fail
call :fb erase boot || goto fail
call :fb erase rootfs || goto fail
call :fb flash boot "!BOOT!" || goto fail
call :flash_rootfs || goto fail
goto finish
:boot
call :files || goto fail
call :choose_boot || goto menu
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
call :flash_rootfs || goto fail
goto finish
:aboot
call :files || goto fail
call :confirm || goto menu
call :waitfast || goto fail
call :fb flash aboot "%ROOT%bin\aboot.mbn" || goto fail
call :fb reboot-bootloader || goto fail
call :waitfast || goto fail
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
echo 写入完成并通过 fastboot 返回；现在重启设备。
echo 首次开机约 1-2 分钟（自动扩容 rootfs），之后 ssh root@192.168.68.1
call :log "写入完成，重启设备"
call :fb reboot || goto fail
echo.
choice /C YN /N /M "是否等待设备上线检测（ping 192.168.68.1，需电脑经 USB 连接设备）? [Y/N] "
if "!errorlevel!"=="1" (
  echo 等待设备上线（最长约 3 分钟，按 Ctrl+C 可跳过）...
  set "ONLINE="
  for /l %%n in (1,1,90) do (
    if not defined ONLINE (
      ping -n 1 -w 1000 192.168.68.1 >nul 2>&1 && set "ONLINE=1"
      if defined ONLINE echo 设备已上线：192.168.68.1 可达，可执行 ssh root@192.168.68.1
      if not defined ONLINE timeout /t 1 /nobreak >nul
    )
  )
  if not defined ONLINE echo 3 分钟内未 ping 通。可能原因：电脑未通过 USB 连接设备、首次开机未完成、或系统未正常启动；可稍后手动 ping 或看 LED 状态。
)
pause
goto menu
:fail
echo.
echo 刷写失败，脚本已停止且没有自动重试。保持设备连接，检查输出后再处理；EDL 9008 始终可救砖。
echo 日志在 work\flash-log.txt，把该文件和本窗口截图发给维护者可定位问题。
call :log "==== 操作失败 MODE=!MODE! ===="
pause
exit /b 1
