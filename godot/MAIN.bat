@echo off
rem Main dan debug versi Godot di laptop, tanpa HP. Buka editor: tambah -e
cd /d "%~dp0"
start "" "%USERPROFILE%\Godot472\bin\Godot_v4.7.2-stable_win64.exe" --path . %*
