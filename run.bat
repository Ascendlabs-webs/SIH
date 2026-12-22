@echo off
setlocal EnableExtensions EnableDelayedExpansion

title VAuth Local Setup and Launcher
cd /d "%~dp0"
set "ROOT=%CD%"
set "BACKEND_DIR=%ROOT%\backend"
set "FRONTEND_DIR=%ROOT%\frontend"
set "VENV_DIR=%BACKEND_DIR%\.venv"
set "VENV_PY=%VENV_DIR%\Scripts\python.exe"
set "VENV_PIP=%VENV_DIR%\Scripts\pip.exe"
set "INSTALLED_FLAG=%VENV_DIR%\.vauth_installed"

set "FORCE_REINSTALL=0"
set "MODE_ARG="
for %%A in (%*) do (
    if /I "%%~A"=="--reinstall" set "FORCE_REINSTALL=1"
    if /I "%%~A"=="reinstall" set "FORCE_REINSTALL=1"
    if /I "%%~A"=="demo" set "MODE_ARG=demo"
    if /I "%%~A"=="ml" set "MODE_ARG=ml"
    if /I "%%~A"=="aasist" set "MODE_ARG=aasist"
    if /I "%%~A"=="spectra" set "MODE_ARG=spectra"
    if /I "%%~A"=="spectra3" set "MODE_ARG=spectra3"
    if /I "%%~A"=="w2v2_aasist" set "MODE_ARG=w2v2_aasist"
)

echo ============================================================
echo   VAuth - Automatic Setup ^& Launcher (Windows)
echo ============================================================
echo.

:: 1. Locate Python 3.10+ (auto-install Python 3.11 if missing)
call :find_python
if not defined SYS_PY (
    echo [INFO] Python 3.10+ not found. Downloading and installing Python 3.11 ...
    call :install_python
    call :refresh_path
    call :find_python
)
if not defined SYS_PY (
    echo [ERROR] Could not install or locate Python 3.11 automatically.
    echo         Please install it from https://www.python.org/downloads/
    echo         and check "Add python.exe to PATH", then re-run run.bat.
    pause
    exit /b 1
)
echo [OK] Python: %SYS_PY%

:: 2. Locate Node.js / npm (auto-install Node.js LTS if missing)
call :find_node
if not defined NODE_OK (
    echo [INFO] Node.js / npm not found. Downloading and installing Node.js LTS ...
    call :install_node
    call :refresh_path
    call :find_node
)
if not defined NODE_OK (
    echo [ERROR] Could not install or locate Node.js LTS automatically.
    echo         Please install it from https://nodejs.org/ and re-run run.bat.
    pause
    exit /b 1
)
for /f "tokens=*" %%V in ('node -v') do echo [OK] Node.js: %%V

:: 3. Check port conflicts
for %%P in (8000 5173) do (
    netstat -ano | findstr ":%%P " | findstr "LISTENING" >nul 2>nul
    if !ERRORLEVEL!==0 (
        echo [WARN] Port %%P is already in use. Close the other app using port %%P if VAuth fails to start.
    )
)

:: 4. Create isolated backend virtualenv if missing
if "%FORCE_REINSTALL%"=="1" if exist "%INSTALLED_FLAG%" del /q "%INSTALLED_FLAG%"

if not exist "%VENV_PY%" (
    echo.
    echo [1/4] Creating isolated Python virtual environment in backend\.venv ...
    %SYS_PY% -m venv "%VENV_DIR%"
    if errorlevel 1 (
        echo [ERROR] Failed to create virtual environment.
        pause
        exit /b 1
    )
) else (
    echo [1/4] Using existing backend\.venv
)

:: 5. Install backend requirements once (or on --reinstall)
if not exist "%INSTALLED_FLAG%" (
    echo [2/4] Installing backend dependencies from backend\requirements.txt ...
    echo       ^(First run downloads PyTorch CPU + ONNX Runtime; please wait.^)
    "%VENV_PY%" -m pip install --upgrade pip
    if errorlevel 1 goto :pip_fail
    "%VENV_PIP%" install -r "%BACKEND_DIR%\requirements.txt"
    if errorlevel 1 goto :pip_fail
    echo ok>"%INSTALLED_FLAG%"
    echo [OK] Backend dependencies installed.
) else (
    echo [2/4] Backend dependencies already installed ^(run "run.bat --reinstall" to refresh^).
)

:: 6. Generate demo audio if missing
if not exist "%ROOT%\data\demo\demo_real.wav" (
    echo [3/4] Generating demo audio clips ...
    "%VENV_PY%" "%ROOT%\scripts\generate_demo_audio.py"
) else if not exist "%ROOT%\data\demo\demo_synthetic.wav" (
    echo [3/4] Generating demo audio clips ...
    "%VENV_PY%" "%ROOT%\scripts\generate_demo_audio.py"
) else (
    echo [3/4] Demo audio already present.
)

:: 7. Install frontend dependencies if missing
if "%FORCE_REINSTALL%"=="1" if exist "%FRONTEND_DIR%\node_modules" (
    echo [4/4] Reinstalling frontend dependencies ...
    pushd "%FRONTEND_DIR%"
    call npm install
    set "NPM_ERR=!ERRORLEVEL!"
    popd
    if not "!NPM_ERR!"=="0" (
        echo [ERROR] npm install failed.
        pause
        exit /b 1
    )
) else if not exist "%FRONTEND_DIR%\node_modules" (
    echo [4/4] Installing frontend dependencies ...
    pushd "%FRONTEND_DIR%"
    call npm install
    set "NPM_ERR=!ERRORLEVEL!"
    popd
    if not "!NPM_ERR!"=="0" (
        echo [ERROR] npm install failed.
        pause
        exit /b 1
    )
) else (
    echo [4/4] Frontend dependencies already installed.
)

:: 8. Optional backend\.env loader
if exist "%BACKEND_DIR%\.env" (
    echo [OK] Loading environment overrides from backend\.env
    for /f "usebackq eol=# tokens=1,* delims==" %%K in ("%BACKEND_DIR%\.env") do (
        set "KEY=%%~K"
        if not "!KEY!"=="" set "!KEY!=%%~L"
    )
)

:: 9. Auto-select detector (override via arg or env var)
if defined MODE_ARG (
    set "VAUTH_DETECTOR=%MODE_ARG%"
) else if not defined VAUTH_DETECTOR (
    if exist "%ROOT%\models\spectra-aasist3.onnx" (
        set "VAUTH_DETECTOR=spectra3"
    ) else if exist "%ROOT%\models\spectra-aasist.onnx" (
        set "VAUTH_DETECTOR=spectra"
    ) else (
        set "VAUTH_DETECTOR=demo"
    )
)

echo.
echo ------------------------------------------------------------
echo   Detector mode : %VAUTH_DETECTOR%
if /I "%VAUTH_DETECTOR%"=="demo" (
    echo   [NOTE] REAL ML weights not found in models\.
    echo          Copy models\spectra-aasist3.onnx for full precision.
) else if /I "%VAUTH_DETECTOR%"=="spectra3" (
    echo   [OK] Found Spectra-AASIST3 ONNX weights ^(best precision^).
    echo        First startup takes ~15 seconds and ~1.3 GB RAM.
)
echo   Backend URL   : http://127.0.0.1:8000
echo   API Docs      : http://127.0.0.1:8000/docs
echo   Frontend URL  : http://127.0.0.1:5173
echo   Demo Bank     : http://127.0.0.1:5173/bank
echo ------------------------------------------------------------
echo.

:: 10. Launch backend and frontend in separate windows
echo Starting VAuth Backend window ...
start "VAuth Backend (%VAUTH_DETECTOR%)" /D "%BACKEND_DIR%" cmd /k "set ""VAUTH_DETECTOR=%VAUTH_DETECTOR%"" && ""%VENV_PY%"" -m uvicorn app.main:app --host 127.0.0.1 --port 8000"

echo Starting VAuth Frontend window ...
start "VAuth Frontend" /D "%FRONTEND_DIR%" cmd /k "npm run dev -- --host 127.0.0.1 --port 5173"

:: Wait briefly for servers to come up, then open browser
if /I "%VAUTH_DETECTOR%"=="spectra3" (
    echo Waiting ~12 seconds for Spectra-AASIST3 to load ...
    timeout /t 12 /nobreak >nul
) else (
    echo Waiting ~5 seconds for servers to start ...
    timeout /t 5 /nobreak >nul
)

start "" "http://127.0.0.1:5173"
echo.
echo Done! Close the "VAuth Backend" and "VAuth Frontend" windows to stop.
echo Tip: To force a mode later, run:  run.bat spectra3   or   run.bat demo
echo      To reinstall packages, run: run.bat --reinstall
exit /b 0

:: ---------------- Subroutines ----------------

:find_python
set "SYS_PY="
where py >nul 2>nul
if %ERRORLEVEL%==0 (
    py -3.11 -c "import sys" >nul 2>nul && set "SYS_PY=py -3.11"
    if not defined SYS_PY py -3.10 -c "import sys" >nul 2>nul && set "SYS_PY=py -3.10"
    if not defined SYS_PY py -3 -c "import sys" >nul 2>nul && set "SYS_PY=py -3"
)
if not defined SYS_PY (
    if exist "%LOCALAPPDATA%\Programs\Python\Python311\python.exe" (
        set "SYS_PY="%LOCALAPPDATA%\Programs\Python\Python311\python.exe""
    )
)
if not defined SYS_PY (
    where python >nul 2>nul && python -c "import sys; raise SystemExit(0 if sys.version_info >= (3,10) else 1)" >nul 2>nul && set "SYS_PY=python"
)
exit /b 0

:install_python
where winget >nul 2>nul
if %ERRORLEVEL%==0 (
    echo       Trying winget ^(Python.Python.3.11^)...
    winget install -e --id Python.Python.3.11 --scope user --silent --accept-package-agreements --accept-source-agreements
    if !ERRORLEVEL!==0 exit /b 0
    echo       winget user install did not succeed, trying direct official installer ...
)
set "PY_INST=%TEMP%\python-3.11.9-amd64.exe"
echo       Downloading Python 3.11.9 from python.org ...
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; Invoke-WebRequest -Uri 'https://www.python.org/ftp/python/3.11.9/python-3.11.9-amd64.exe' -OutFile '%PY_INST%'"
if not exist "%PY_INST%" exit /b 1
echo       Installing Python 3.11.9 ^(adding to PATH^)...
"%PY_INST%" /passive InstallAllUsers=0 PrependPath=1 Include_test=0
del /q "%PY_INST%" >nul 2>nul
exit /b 0

:find_node
set "NODE_OK="
if exist "C:\Program Files\nodejs\node.exe" set "PATH=C:\Program Files\nodejs;%PATH%"
where node >nul 2>nul && where npm >nul 2>nul && set "NODE_OK=1"
exit /b 0

:install_node
where winget >nul 2>nul
if %ERRORLEVEL%==0 (
    echo       Trying winget ^(OpenJS.NodeJS.LTS^)...
    winget install -e --id OpenJS.NodeJS.LTS --silent --accept-package-agreements --accept-source-agreements
    if !ERRORLEVEL!==0 exit /b 0
    echo       winget install did not succeed, trying direct official MSI ...
)
set "NODE_INST=%TEMP%\node-lts-x64.msi"
echo       Downloading latest Node.js LTS MSI from nodejs.org ...
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; $lts = (Invoke-RestMethod 'https://nodejs.org/dist/index.json' | Where-Object { $_.lts } | Select-Object -First 1).version; $url = 'https://nodejs.org/dist/' + $lts + '/node-' + $lts + '-x64.msi'; Invoke-WebRequest -Uri $url -OutFile '%NODE_INST%'"
if not exist "%NODE_INST%" exit /b 1
echo       Installing Node.js LTS ...
msiexec /i "%NODE_INST%" /passive /norestart
del /q "%NODE_INST%" >nul 2>nul
exit /b 0

:refresh_path
for /f "usebackq tokens=*" %%P in (`powershell -NoProfile -Command "[Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')"`) do set "PATH=%%P"
if exist "C:\Program Files\nodejs\node.exe" set "PATH=C:\Program Files\nodejs;%PATH%"
if exist "%LOCALAPPDATA%\Programs\Python\Python311\python.exe" set "PATH=%LOCALAPPDATA%\Programs\Python\Python311;%LOCALAPPDATA%\Programs\Python\Python311\Scripts;%PATH%"
exit /b 0

:pip_fail
echo.
echo [ERROR] Failed to install backend dependencies.
echo         Check your internet connection and Python version (3.11 recommended).
pause
exit /b 1
