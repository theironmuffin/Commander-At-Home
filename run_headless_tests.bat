@echo off
setlocal enabledelayedexpansion

REM ============================================================================
REM Commander At Home - Automated Headless Test Runner
REM Usage:
REM   run_headless_tests.bat              -> Run full regression + AI soak
REM   run_headless_tests.bat --quick      -> Fast unit/regression only (no AI soak)
REM   run_headless_tests.bat --suite=11   -> Run only Suite 11 (recent mechanics)
REM   run_headless_tests.bat --quiet      -> Print only suite summaries & failures
REM ============================================================================

set "PROJECT_DIR=C:\Users\tsysm\Documents\commander-at-home"
if not exist "%PROJECT_DIR%\project.godot" (
    if exist "%~dp0project.godot" (
        set "PROJECT_DIR=%~dp0"
        if "!PROJECT_DIR:~-1!"=="\" set "PROJECT_DIR=!PROJECT_DIR:~0,-1!"
    ) else (
        echo [ERROR] Could not find project.godot in "%PROJECT_DIR%".
        pause
        exit /b 1
    )
)

REM Locate Godot executable (check GODOT_EXE env var, PATH, and common Windows locations)
set "GODOT_BIN=%GODOT_EXE%"
if "%GODOT_BIN%"=="" (
    where godot >nul 2>&1 && set "GODOT_BIN=godot"
)
if "%GODOT_BIN%"=="" (
    where godot4 >nul 2>&1 && set "GODOT_BIN=godot4"
)
if "%GODOT_BIN%"=="" (
    for %%P in (
        "%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
        "%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
        "%LOCALAPPDATA%\Programs\Godot\Godot_v4.7.2-stable_win64_console.exe"
        "C:\Program Files\Godot\Godot_v4.7.2-stable_win64_console.exe"
        "C:\Godot\godot.exe"
    ) do (
        if exist %%P set "GODOT_BIN=%%~P"
    )
)
if "%GODOT_BIN%"=="" (
    for /f "delims=" %%F in ('dir /b /s "%USERPROFILE%\Downloads\Godot*console*.exe" "%USERPROFILE%\Desktop\Godot*console*.exe" 2^>nul') do (
        if "!GODOT_BIN!"=="" set "GODOT_BIN=%%F"
    )
)
if "%GODOT_BIN%"=="" (
    for /f "delims=" %%F in ('dir /b /s "%USERPROFILE%\Downloads\Godot*.exe" "%USERPROFILE%\Desktop\Godot*.exe" 2^>nul') do (
        if "!GODOT_BIN!"=="" set "GODOT_BIN=%%F"
    )
)

if "%GODOT_BIN%"=="" (
    echo [ERROR] Godot executable not found.
    echo Set GODOT_EXE or add Godot to your PATH, e.g.:
    echo   set GODOT_EXE=C:\Path\To\Godot_v4.7.2-stable_win64_console.exe
    pause
    exit /b 1
)

echo ============================================================================
echo  Project: %PROJECT_DIR%
echo  Godot:   %GODOT_BIN%
echo  Args:    %*
echo ============================================================================

pushd "%PROJECT_DIR%"
"%GODOT_BIN%" --headless --path "%PROJECT_DIR%" --script res://test_soak.gd --log-file "%PROJECT_DIR%\soak_log.txt" -- %*
set "TEST_EXIT=%ERRORLEVEL%"
popd

echo.
if %TEST_EXIT% EQU 0 (
    echo [OK] All headless tests PASSED. Log saved to "%PROJECT_DIR%\soak_log.txt"
) else (
    echo [FAIL] One or more headless tests FAILED ^(exit code %TEST_EXIT%^). Check "%PROJECT_DIR%\soak_log.txt"
)

if "%NO_PAUSE%"=="" pause
exit /b %TEST_EXIT%
