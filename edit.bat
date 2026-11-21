@echo off
setlocal
set GODOT=%~dp0tools\godot\Godot_v4.8-beta2_win64.exe
if not exist "%GODOT%" (
  echo Missing %GODOT%
  echo Copy Godot_v4.8-beta2_win64.exe into tools\godot\
  exit /b 1
)
start "" "%GODOT%" --path "%~dp0." --editor "%~dp0scenes\ember_village_island\ember_village_island.tscn"
