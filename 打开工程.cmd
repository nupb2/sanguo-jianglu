@echo off
setlocal
chcp 65001 >nul
call "%~dp0开始游戏.cmd" --editor
exit /b %errorlevel%
