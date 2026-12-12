@echo off
rem Satu "HP" di laptop untuk mencoba mabar; lawannya HP asli.
cd /d "%~dp0"
set GODOT=%USERPROFILE%\Godot472\bin\Godot_v4.7.2-stable_win64.exe
start "" "%GODOT%" --path . --resolution 412x892 --position 520,40 %* -- hp=1
