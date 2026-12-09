@echo off
setlocal
cd /d "%~dp0.."
chcp 936 >nul
call "%~dp0..\一键刷入工具.bat" rootfs
exit /b %errorlevel%
