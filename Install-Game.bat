@echo off
setlocal
set "SOURCE=%~dp0build"
set "DEST=%LOCALAPPDATA%\Programs\Shattered-Duat"
if not exist "%SOURCE%\SHATTERED_DUAT.exe" (
  echo SHATTERED_DUAT.exe is missing from the build folder.
  echo Export the Windows Desktop build first, then run this installer again.
  pause
  exit /b 1
)
if not exist "%DEST%" mkdir "%DEST%"
copy /Y "%SOURCE%\SHATTERED_DUAT.exe" "%DEST%\SHATTERED_DUAT.exe" >nul
if errorlevel 1 (
  echo Could not copy the game into your Local Programs folder.
  pause
  exit /b 1
)
echo.
echo SHATTERED DUAT was installed for this Windows account at:
echo %DEST%
echo.
echo Starting the game...
start "SHATTERED DUAT - Shams Al-Ramad" "%DEST%\SHATTERED_DUAT.exe"
endlocal
