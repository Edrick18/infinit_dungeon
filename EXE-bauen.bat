@echo off
rem Doppelklick: laesst erst alle Selbsttests laufen, baut dann
rem build\MapboundDepths.exe (alles in einer Datei), prueft deren Inhalt und
rem packt daneben eine ZIP zum Weitergeben. Ohne gruene Tests wird nicht gebaut.
rem Braucht die portable Godot-Engine in godot\ und die Export-Vorlagen 4.7
rem (sind installiert).
rem Bewusste Schnell-Builds, nicht zum Weitergeben:
rem   EXE-bauen.bat schnell       nur die kurzen Tests (tests-laufen -Schnell)
rem   EXE-bauen.bat ohne-tests    gar keine Tests
setlocal
cd /d "%~dp0"
set GODOT=godot\Godot_v4.7-stable_win64_console.exe
set TESTS=voll
if /i "%~1"=="schnell" set TESTS=schnell
if /i "%~1"=="ohne-tests" set TESTS=keine
if not "%~1"=="" if "%TESTS%"=="voll" goto schalter_unbekannt

if not exist "%GODOT%" (
    echo Godot nicht gefunden: %GODOT%
    pause
    exit /b 1
)
if not exist build mkdir build

echo [1/5] Importiere Ressourcen ...
"%GODOT%" --headless --path . --import --quit >nul 2>&1

if "%TESTS%"=="keine" goto tests_aus
if "%TESTS%"=="schnell" goto tests_schnell
echo [2/5] Selbsttests, voller Lauf ...
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0tests-laufen.ps1"
if errorlevel 1 goto tests_rot
goto bauen

:tests_schnell
echo [2/5] Selbsttests, SCHNELL-LAUF ...
echo ACHTUNG: Schnell-Build, die langen Tests laufen nicht mit.
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0tests-laufen.ps1" -Schnell
if errorlevel 1 goto tests_rot
goto bauen

:tests_aus
echo [2/5] ACHTUNG: Selbsttests UEBERSPRUNGEN (Aufruf mit ohne-tests).

:bauen
echo [3/5] Baue build\MapboundDepths.exe ...
"%GODOT%" --headless --path . --export-release "Windows Desktop" build\MapboundDepths.exe
if errorlevel 1 goto fehler
if not exist build\MapboundDepths.exe goto fehler

rem Vor dem Packen: Eine EXE mit KI-Bruecke oder Entwicklerwerkzeugen soll gar
rem nicht erst in der ZIP landen.
echo [4/5] Pruefe den Inhalt der EXE ...
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0release-pruefen.ps1"
if errorlevel 1 goto release_rot

echo [5/5] Packe build\MapboundDepths.zip ...
powershell -NoProfile -Command "Compress-Archive -Path 'build\MapboundDepths.exe','README.md','LICENSES.txt' -DestinationPath 'build\MapboundDepths.zip' -Force"

echo.
echo Fertig: build\MapboundDepths.exe
if "%TESTS%"=="schnell" echo ACHTUNG: SCHNELL-BUILD mit verkuerztem Testlauf. Nicht zum Weitergeben.
if "%TESTS%"=="keine" echo ACHTUNG: BUILD OHNE TESTS. Nicht zum Weitergeben.
explorer build
pause
exit /b 0

:schalter_unbekannt
echo Unbekannter Schalter: %~1
echo Erlaubt: schnell  oder  ohne-tests  (ohne Schalter: voller Testlauf)
pause
exit /b 2

:tests_rot
echo.
echo Abbruch: Die Selbsttests sind nicht gruen. Es wurde NICHT gebaut,
echo die bisherige EXE in build\ ist unveraendert.
pause
exit /b 1

:release_rot
echo.
echo Abbruch: Die neue build\MapboundDepths.exe hat die Inhaltspruefung nicht
echo bestanden. NICHT weitergeben. Die ZIP wurde nicht neu gepackt und stammt
echo noch vom vorigen Bau.
pause
exit /b 1

:fehler
echo.
echo Export fehlgeschlagen - siehe Meldungen oben.
pause
exit /b 1
