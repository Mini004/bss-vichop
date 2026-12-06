@echo off
rem Private-server Vic Hop setup: watchers in this session, links for main (vichop-setup.ps1)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0vichop-setup.ps1" %*
pause
