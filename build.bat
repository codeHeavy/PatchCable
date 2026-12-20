@echo off
setlocal

set "ODIN=odin"
where odin >nul 2>&1
if errorlevel 1 (
    if exist "%LOCALAPPDATA%\Microsoft\WinGet\Packages\odin-lang.Odin_Microsoft.Winget.Source_8wekyb3d8bbwe\dist\odin.exe" (
        set "ODIN=%LOCALAPPDATA%\Microsoft\WinGet\Packages\odin-lang.Odin_Microsoft.Winget.Source_8wekyb3d8bbwe\dist\odin.exe"
    )
)

if "%VSCMD_VER%"=="" (
    if exist "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" (
        call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
    )
)

if "%1"=="test" goto :test_all
if "%1"=="test-platform" goto :test_platform
if "%1"=="test-core" goto :test_core
if "%1"=="test-win32" goto :test_win32
if "%1"=="run" goto :build_and_run_debug
if "%1"=="run-release" goto :build_and_run_release
if "%1"=="release" goto :build_release

:build_debug
if not exist build\debug mkdir build\debug
echo [Build] Compiling icon resource...
if exist assets\patchcable.rc rc /nologo /fo build\debug\patchcable.res assets\patchcable.rc
echo [Build] Compiling PatchCable (debug)...
"%ODIN%" build src -out:build\debug\PatchCable.exe -debug -subsystem:windows -resource:build\debug\patchcable.res
if errorlevel 1 exit /b 1
echo [Build] Done: build\debug\PatchCable.exe
exit /b 0

:build_release
if not exist build\release mkdir build\release
echo [Build] Compiling icon resource...
if exist assets\patchcable.rc rc /nologo /fo build\release\patchcable.res assets\patchcable.rc
echo [Build] Compiling PatchCable (release)...
"%ODIN%" build src -out:build\release\PatchCable.exe -o:speed -subsystem:windows -resource:build\release\patchcable.res
if errorlevel 1 exit /b 1
echo [Build] Done: build\release\PatchCable.exe
exit /b 0

:build_and_run_debug
call "%~f0"
if errorlevel 1 exit /b 1
start "" build\debug\PatchCable.exe
exit /b 0

:build_and_run_release
call "%~f0" release
if errorlevel 1 exit /b 1
start "" build\release\PatchCable.exe
exit /b 0

:test_platform
if not exist build\tests mkdir build\tests
echo [Test] Running platform boundary tests...
"%ODIN%" test tests\platform -out:build\tests\test_platform.exe
if errorlevel 1 exit /b 1
echo [Test] Platform tests PASSED.
exit /b 0

:test_core
if not exist build\tests mkdir build\tests
echo [Test] Running core tests...
"%ODIN%" test tests\core -out:build\tests\test_core.exe
if errorlevel 1 exit /b 1
echo [Test] Core tests PASSED.
exit /b 0

:test_win32
if not exist build\tests mkdir build\tests
echo [Test] Running Win32 WASAPI smoke tests...
"%ODIN%" test tests\win32 -out:build\tests\test_win32.exe
if errorlevel 1 exit /b 1
echo [Test] Win32 tests PASSED.
exit /b 0

:test_all
call "%~f0" test-platform
if errorlevel 1 exit /b 1
call "%~f0" test-core
if errorlevel 1 exit /b 1
call "%~f0" test-win32
if errorlevel 1 exit /b 1
echo [Test] ALL TESTS PASSED.
exit /b 0
