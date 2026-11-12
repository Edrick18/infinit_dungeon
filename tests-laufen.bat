@echo off
rem Doppelklick: startet den Skript-Check und alle Selbsttests (tests-laufen.ps1).
rem Kein Test beruehrt dabei die echten Spielstaende; der Benutzerordner wird
rem nach build\testlauf\benutzer umgeleitet.
rem Schalter werden durchgereicht:
rem   tests-laufen.bat -Schnell            ohne die langen Tests
rem   tests-laufen.bat -Nur combat,save    nur die genannten Tests
rem Fuer Aufrufe aus anderen Skripten tests-laufen.ps1 direkt starten (ohne Pause).
setlocal
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0tests-laufen.ps1" %*
set CODE=%ERRORLEVEL%
echo.
pause
exit /b %CODE%
