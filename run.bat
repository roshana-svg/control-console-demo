@echo off
setlocal EnableExtensions
cd /d "%~dp0"
title Control Console
echo.
echo  Control Console
echo  ---------------

rem ---- 1. Find Python 3.10 or newer ----
set "PY="
py -3 -c "import sys" >nul 2>nul && set "PY=py -3"
if not defined PY python -c "import sys" >nul 2>nul && set "PY=python"
if not defined PY goto :nopython
%PY% -c "import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)" >nul 2>nul
if errorlevel 1 goto :oldpython

rem ---- 2. Virtual environment in the .venv folder ----
if exist ".venv\Scripts\python.exe" goto :venv_ok
echo  Creating the virtual environment, one time only ...
%PY% -m venv ".venv"
if errorlevel 1 goto :venvfail
if not exist ".venv\Scripts\python.exe" goto :venvfail
:venv_ok
set "VPY=%CD%\.venv\Scripts\python.exe"

rem ---- 3. Install requirements.txt on the first run, or when it changes ----
set "NEED=1"
if exist ".venv\req-main.txt" (
  fc /b "requirements.txt" ".venv\req-main.txt" >nul 2>nul && set "NEED=0"
)
if "%NEED%"=="0" goto :deps_ok
echo  Installing packages from requirements.txt. The first run takes a few minutes ...
"%VPY%" -m pip install --disable-pip-version-check -q --upgrade pip
"%VPY%" -m pip install --disable-pip-version-check -q -r "requirements.txt"
if errorlevel 1 goto :pipfail
copy /y "requirements.txt" ".venv\req-main.txt" >nul
:deps_ok

rem ---- 4. Start the console. Settings come from the .env file, created on first run ----
"%VPY%" "scripts\run_console.py" %*
set "CODE=%ERRORLEVEL%"
echo.
echo  The console has stopped. Exit code %CODE%.
pause
exit /b %CODE%

:nopython
echo.
echo  Python was not found. Install Python 3.12 from https://www.python.org/downloads/
echo  and tick "Add python.exe to PATH" in the installer, or run this in a terminal:
echo      winget install Python.Python.3.12
echo  Then double-click run.bat again.
goto :fail

:oldpython
echo.
echo  This needs Python 3.10 or newer. Install Python 3.12 from python.org and run again.
goto :fail

:venvfail
echo.
echo  Could not create the virtual environment in the .venv folder.
echo  Delete the .venv folder if it exists, and try again.
goto :fail

:pipfail
echo.
echo  Installing the packages failed. Check the internet connection, or the proxy, and run again.
goto :fail

:fail
echo.
pause
exit /b 1
