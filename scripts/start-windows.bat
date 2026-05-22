@echo off
setlocal EnableExtensions EnableDelayedExpansion

rem Firefly Windows one-click bootstrapper.
rem Installs Node.js LTS and FFmpeg via winget when missing, then starts server.

set "SCRIPT_DIR=%~dp0"
for %%I in ("%SCRIPT_DIR%..") do set "ROOT_DIR=%%~fI"
set "SERVER_DIR=%ROOT_DIR%\server"

echo.
echo [INFO] Firefly Windows startup
echo [INFO] Root: %ROOT_DIR%
echo [INFO] Server: %SERVER_DIR%
echo.

if not exist "%SERVER_DIR%\server.js" (
  echo [ERROR] Cannot find server.js under "%SERVER_DIR%".
  pause
  exit /b 1
)

call :ensure_winget
if errorlevel 1 exit /b 1

call :ensure_node
if errorlevel 1 exit /b 1

call :ensure_ffmpeg
if errorlevel 1 exit /b 1

call :ensure_server_env
if errorlevel 1 exit /b 1

call :install_server_deps
if errorlevel 1 exit /b 1

echo.
echo [INFO] Starting Firefly server...
echo [INFO] Open from phone/browser: http://^<this-pc-ip^>:8080/terminal?token=^<WS_TOKEN^>
echo [INFO] Press Ctrl+C to stop.
echo.

cd /d "%SERVER_DIR%"
node server.js
set "SERVER_EXIT=%ERRORLEVEL%"

echo.
echo [WARN] Server exited with code %SERVER_EXIT%.
pause
exit /b %SERVER_EXIT%

:ensure_winget
where winget >nul 2>nul
if errorlevel 1 (
  echo [ERROR] winget is required to auto-install dependencies.
  echo [ERROR] Install "App Installer" from Microsoft Store, then run this script again.
  pause
  exit /b 1
)
exit /b 0

:ensure_node
where node >nul 2>nul
if errorlevel 1 (
  echo [WARN] Node.js not found. Installing Node.js LTS with winget...
  winget install --id OpenJS.NodeJS.LTS --exact --source winget --accept-package-agreements --accept-source-agreements
  if errorlevel 1 (
    echo [ERROR] Node.js installation failed.
    pause
    exit /b 1
  )
  call :refresh_path
)

where node >nul 2>nul
if errorlevel 1 (
  echo [ERROR] Node.js was installed but is not visible in this terminal.
  echo [ERROR] Close this window and run scripts\start-windows.bat again.
  pause
  exit /b 1
)

for /f "tokens=1 delims=." %%V in ('node -p "process.versions.node"') do set "NODE_MAJOR=%%V"
if "%NODE_MAJOR%"=="" set "NODE_MAJOR=0"
if %NODE_MAJOR% LSS 18 (
  echo [WARN] Node.js version is too old. Installing Node.js LTS with winget...
  winget install --id OpenJS.NodeJS.LTS --exact --source winget --accept-package-agreements --accept-source-agreements
  if errorlevel 1 (
    echo [ERROR] Node.js upgrade failed.
    pause
    exit /b 1
  )
  call :refresh_path
)

for /f "delims=" %%V in ('node -v') do echo [INFO] Node.js %%V - OK
where npm >nul 2>nul
if errorlevel 1 (
  echo [ERROR] npm not found. Reinstall Node.js LTS or reopen this terminal.
  pause
  exit /b 1
)
for /f "delims=" %%V in ('npm -v') do echo [INFO] npm %%V - OK
exit /b 0

:ensure_ffmpeg
where ffmpeg >nul 2>nul
if errorlevel 1 (
  echo [WARN] FFmpeg not found. Installing FFmpeg with winget...
  winget install --id Gyan.FFmpeg --exact --source winget --accept-package-agreements --accept-source-agreements
  if errorlevel 1 (
    echo [ERROR] FFmpeg installation failed.
    pause
    exit /b 1
  )
  call :refresh_path
)

where ffmpeg >nul 2>nul
if errorlevel 1 (
  call :find_ffmpeg_exe
)

where ffmpeg >nul 2>nul
if errorlevel 1 (
  if not defined FFMPEG_PATH (
    echo [ERROR] FFmpeg was installed but ffmpeg.exe is not visible in PATH.
    echo [ERROR] Close this window and run scripts\start-windows.bat again, or set FFMPEG_PATH.
    pause
    exit /b 1
  )
)

if defined FFMPEG_PATH (
  echo [INFO] FFmpeg: %FFMPEG_PATH%
  "%FFMPEG_PATH%" -hide_banner -devices 2>&1 | findstr /i "gdigrab" >nul
) else (
  for /f "delims=" %%V in ('ffmpeg -version 2^>nul ^| findstr /b /c:"ffmpeg version"') do echo [INFO] %%V
  ffmpeg -hide_banner -devices 2>&1 | findstr /i "gdigrab" >nul
)

if errorlevel 1 (
  echo [ERROR] This FFmpeg build does not expose the Windows gdigrab device.
  echo [ERROR] Install a full Windows FFmpeg build, for example Gyan.FFmpeg.
  pause
  exit /b 1
)

echo [INFO] FFmpeg gdigrab - OK
exit /b 0

:ensure_server_env
if not defined TMUX_SESSION_PATH set "TMUX_SESSION_PATH=%USERPROFILE%"
if not defined SCREEN_STREAM_INPUT set "SCREEN_STREAM_INPUT=desktop"
if not defined WINDOWS_SHELL set "WINDOWS_SHELL=powershell.exe"
if not defined WINDOWS_SHELL_ARGS set "WINDOWS_SHELL_ARGS=-NoLogo"
exit /b 0

:install_server_deps
cd /d "%SERVER_DIR%"
if not exist "package.json" (
  echo [ERROR] package.json not found in "%SERVER_DIR%".
  pause
  exit /b 1
)

if not exist "node_modules" (
  echo [INFO] Installing server npm dependencies...
  npm install
  if errorlevel 1 (
    echo [ERROR] npm install failed.
    pause
    exit /b 1
  )
) else (
  echo [INFO] server\node_modules already exists.
)

exit /b 0

:refresh_path
set "PATH=%ProgramFiles%\nodejs;%ProgramFiles%\ffmpeg\bin;%LOCALAPPDATA%\Microsoft\WinGet\Links;%PATH%"
for /f "tokens=2,*" %%A in ('reg query "HKCU\Environment" /v Path 2^>nul ^| findstr /i "Path"') do set "PATH=%PATH%;%%B"
for /f "tokens=2,*" %%A in ('reg query "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" /v Path 2^>nul ^| findstr /i "Path"') do set "PATH=%PATH%;%%B"
exit /b 0

:find_ffmpeg_exe
for /f "delims=" %%F in ('powershell -NoProfile -ExecutionPolicy Bypass -Command "$roots=@($env:LOCALAPPDATA + '\Microsoft\WinGet\Packages',$env:ProgramFiles,$env:ProgramFiles + '\ffmpeg'); foreach($r in $roots){ if(Test-Path $r){ Get-ChildItem -Path $r -Filter ffmpeg.exe -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName } }"') do (
  if not defined FFMPEG_PATH set "FFMPEG_PATH=%%F"
)
exit /b 0
