@echo off
setlocal EnableExtensions DisableDelayedExpansion

set "angle_target=%~1"
if not defined angle_target set "angle_target=all"
if not "%~2"=="" goto :usage
for %%T in (all build package) do if /i "%angle_target%"=="%%T" goto :setup
if "%~1"=="-h" goto :help
if "%~1"=="--help" goto :help
if "%~1"=="/?" goto :help

:usage
call :help 1>&2
exit /b 2

:help
echo Usage: build-windows.bat [all^|build^|package]
echo   all       Build, verify and package ANGLE for Windows x64 (default).
echo   build     Build the D3D11 DLLs in .build\windows without packaging.
echo   package   Verify and package the last build without downloading ANGLE.
echo Options: ANGLE_REF (default chromium/7499), JOBS (default 4).
echo Outputs: dist\ANGLE-windows-x64 and ANGLE-windows-x64.zip
exit /b 0

:setup
where.exe pwsh.exe >nul 2>&1
if errorlevel 1 (
    echo Error: Install PowerShell 7.4 or later and add pwsh.exe to PATH. 1>&2
    exit /b 1
)

rem Use the x64 compiler and dumpbin for the package checks.
if defined vs2022_install goto :visualstudio
pushd "%ProgramFiles(x86)%\Microsoft Visual Studio\Installer" || goto :missingvs
for /f "delims=" %%I in ('.\vswhere.exe -latest -version "[17.0,18.0)" -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath') do set "vs2022_install=%%I"
popd

:visualstudio
if not exist "%vs2022_install%\Common7\Tools\VsDevCmd.bat" goto :missingvs
call "%vs2022_install%\Common7\Tools\VsDevCmd.bat" -arch=x64 -host_arch=x64
if errorlevel 1 exit /b %errorlevel%
rem The architecture check parses dumpbin's English "8664 machine" output.
set "VSLANG=1033"
pwsh.exe -NoLogo -NoProfile -File "%~dp0scripts\build-windows.ps1" -Target %angle_target%
exit /b %errorlevel%

:missingvs
echo Error: Visual Studio 2022 with the x64 C++ tools and Windows SDK is required. 1>&2
exit /b 1
