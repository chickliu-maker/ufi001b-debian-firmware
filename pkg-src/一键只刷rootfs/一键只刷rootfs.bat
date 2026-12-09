@echo off
setlocal
cd /d "%~dp0.."
chcp 936 >nul
if not exist "%~dp0..\一键刷入工具.bat" (echo 找不到上一层的一键刷入工具.bat，请确认压缩包完整解压且文件名未乱码 & pause & exit /b 1)
call "%~dp0..\一键刷入工具.bat" rootfs
set "RC=%errorlevel%"
if not "%RC%"=="0" (echo 刷机工具返回错误 %RC% & pause)
exit /b %RC%
