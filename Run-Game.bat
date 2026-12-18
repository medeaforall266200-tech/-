@echo off
setlocal
set "GAME=%~dp0build\SHATTERED_DUAT.exe"
if not exist "%GAME%" (
  echo SHATTERED_DUAT.exe is missing. Build the Windows export first.
  pause
  exit /b 1
)
start "SHATTERED DUAT - Shams Al-Ramad" "%GAME%"
endlocal
