@echo off
setlocal enabledelayedexpansion

REM ============================================================================
REM Commander At Home - Headless AI Self-Play Trainer
REM Usage:
REM   run_ai_training.bat                     -> 25 games, 18 turns max
REM   run_ai_training.bat --games=100         -> 100 games
REM   run_ai_training.bat --games=50 --turns=20 --explore=0.14
REM   run_ai_training.bat --reset --games=50  -> Reset AI profile & train 50 games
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
    echo [ERROR] Godot executable not found. Set GODOT_EXE or add Godot to PATH.
    pause
    exit /b 1
)

echo ============================================================================
echo  Project: %PROJECT_DIR%
echo  Godot:   %GODOT_BIN%
echo  Args:    %*
echo ============================================================================

pushd "%PROJECT_DIR%"
"%GODOT_BIN%" --headless --path "%PROJECT_DIR%" --script res://train_ai.gd --log-file "%PROJECT_DIR%\ai_train_log.txt" -- %*
set "TRAIN_EXIT=%ERRORLEVEL%"
popd

echo.
if %TRAIN_EXIT% EQU 0 (
    echo [OK] AI training finished. Profile updated in user://ai_learning_profile.json
) else (
    echo [FAIL] AI training exited with code %TRAIN_EXIT%. Check "%PROJECT_DIR%\ai_train_log.txt"
)

if "%NO_PAUSE%"=="" pause
exit /b %TRAIN_EXIT%
