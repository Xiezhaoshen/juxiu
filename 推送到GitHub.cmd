@echo off
chcp 65001 >nul
setlocal

REM ============================================================
REM  Push juxiu-ios to GitHub
REM  Repo: https://github.com/Xiezhaoshen/juxiu.git
REM
REM  Requires Git for Windows:
REM      https://git-scm.com/download/win
REM ============================================================

set "REPO_URL=https://github.com/Xiezhaoshen/juxiu.git"
set "SCRIPT=%~dp0Scripts\push-to-github.ps1"

echo.
echo ============================================
echo   Push juxiu-ios to GitHub
echo   %REPO_URL%
echo ============================================
echo.

if not exist "%SCRIPT%" (
    echo [ERROR] Script not found:
    echo         %SCRIPT%
    echo.
    pause
    exit /b 1
)

where git >nul 2>nul
if errorlevel 1 (
    echo [ERROR] git is not installed.
    echo.
    echo   Download and install Git for Windows:
    echo       https://git-scm.com/download/win
    echo.
    echo   Keep default options. After install, CLOSE all terminals
    echo   and run this file again.
    echo.
    pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -RepoUrl "%REPO_URL%"

echo.
pause
