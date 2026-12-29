@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul
set "ENGINE=%GODOT_BIN%"
if not defined ENGINE for %%G in (godot.exe godot4.exe Godot_v4.8-stable_win64.exe) do if not defined ENGINE if not "%%~$PATH:G"=="" set "ENGINE=%%~$PATH:G"
if not defined ENGINE goto missing
if not exist "%ENGINE%" goto missing
set "PROJECT=%~dp0."
if /i "%~1"=="--editor" goto editor
if not exist "%~dp0.godot\global_script_class_cache.cfg" goto import
if not exist "%~dp0.godot\imported" goto import
goto launch
:import
"%ENGINE%" --headless --editor --path "%PROJECT%" --import
if errorlevel 1 exit /b 1
:launch
if /i "%~1"=="--test" goto check
if /i "%~1"=="--warriors" goto warriors
if /i "%~1"=="--quick-duel" goto quick
"%ENGINE%" --path "%PROJECT%"
exit /b %errorlevel%
:editor
"%ENGINE%" --editor --path "%PROJECT%"
exit /b %errorlevel%
:warriors
"%ENGINE%" --path "%PROJECT%" -- --warriors
exit /b %errorlevel%
:quick
"%ENGINE%" --path "%PROJECT%" -- --quick-duel
exit /b %errorlevel%
:check
"%ENGINE%" --headless --path "%PROJECT%" --quit-after 120 -- --quick-duel
exit /b %errorlevel%
:missing
echo 找不到 Godot 4.8。请用 Godot 导入本目录中的 project.godot 并按 F5。
echo 也可以将 GODOT_BIN 设为 Godot 可执行文件的完整路径，再运行此脚本。
pause
exit /b 1
