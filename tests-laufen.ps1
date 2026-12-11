# Testlauf für Mapbound Depths: erst der Skript-Check, dann alle Selbsttests
# aus scripts\dev\*_selftest.gd, nacheinander und ohne Fenster (--headless).
#
#   tests-laufen.ps1                    alle Tests
#   tests-laufen.ps1 -Schnell           ohne die langen Tests (siehe $LangeTests)
#   tests-laufen.ps1 -Nur combat,save   nur die genannten Tests (auch skript_check);
#                                       hat Vorrang vor -Schnell
#   tests-laufen.ps1 -ZeitlimitSekunden 900   Zeitlimit je Test (Standard 600)
#
# Nacheinander statt parallel: Die Tests teilen sich Testdateien, die
# Wegwerf-Slots 96 bis 99 und einen festen Netzwerk-Port.
#
# Der Benutzerordner wird umgeleitet: Godot legt user:// unter
# %APPDATA%\Godot\app_userdata\Infinit Dungeon an. Die Godot-Prozesse dieses
# Laufs bekommen deshalb ein eigenes APPDATA in build\testlauf\benutzer; die
# echten Spielstände und Einstellungen bleiben unberührt.
#
# Exitcode: 0 = alles bestanden, 1 = mindestens ein Test rot, 2 = Lauf nicht möglich.
param(
	[switch]$Schnell,
	[string[]]$Nur = @(),
	# Ein hängender Test darf den Lauf (und den EXE-Bau) nicht für immer aufhalten.
	[int]$ZeitlimitSekunden = 600
)

$ErrorActionPreference = 'Stop'

$Projekt = Split-Path -Parent $MyInvocation.MyCommand.Path
$Godot = Join-Path $Projekt 'godot\Godot_v4.7-stable_win64_console.exe'
$Arbeit = Join-Path $Projekt 'build\testlauf'
$Benutzer = Join-Path $Arbeit 'benutzer'
$Logs = Join-Path $Arbeit 'logs'
# Gemessen am 2026-11-13: balance rund 115 s, layout rund 49 s, kampfszene rund
# 16 s, alle anderen unter 11 s. -Schnell lässt balance und layout aus.
$LangeTests = @('balance', 'layout')

if (-not (Test-Path -LiteralPath $Godot)) {
	Write-Host "Godot nicht gefunden: $Godot"
	exit 2
}

# --- Testliste: der Ordner ist die Quelle, neue Tests laufen von selbst mit ---
$Selftests = @(Get-ChildItem -LiteralPath (Join-Path $Projekt 'scripts\dev') -File |
	Where-Object { $_.Name -like '*_selftest.gd' } |
	Sort-Object Name |
	ForEach-Object { $_.Name -replace '_selftest\.gd$', '' })
if ($Selftests.Count -eq 0) {
	Write-Host 'Keine Selbsttests in scripts\dev gefunden.'
	exit 2
}
$Alle = @('skript_check') + $Selftests

# "-Nur a,b" kommt über -File als ein einziger Text an: selbst an Kommas trennen.
$Gewuenscht = @($Nur | ForEach-Object { $_ -split ',' } |
	ForEach-Object { ($_.Trim() -replace '\.gd$', '') -replace '_selftest$', '' } |
	Where-Object { $_ -ne '' })
$Ausgelassen = @()
if ($Gewuenscht.Count -gt 0) {
	$Unbekannt = @($Gewuenscht | Where-Object { $Alle -notcontains $_ })
	if ($Unbekannt.Count -gt 0) {
		Write-Host ("Unbekannter Test: " + ($Unbekannt -join ', '))
		Write-Host ("Vorhanden: " + ($Alle -join ', '))
		exit 2
	}
	$Liste = @($Alle | Where-Object { $Gewuenscht -contains $_ })
} elseif ($Schnell) {
	$Ausgelassen = @($Alle | Where-Object { $LangeTests -contains $_ })
	$Liste = @($Alle | Where-Object { $LangeTests -notcontains $_ })
} else {
	$Liste = $Alle
}

# --- Arbeitsordner: vor jedem Lauf leer, damit kein alter Stand mitspielt ---
try {
	foreach ($Ordner in @($Benutzer, $Logs)) {
		if (Test-Path -LiteralPath $Ordner) {
			Remove-Item -LiteralPath $Ordner -Recurse -Force
		}
		New-Item -ItemType Directory -Path $Ordner -Force | Out-Null
	}
	# Ohne .gdignore würde der Godot-Editor Bilder aus dem Testordner als
	# Projektdateien einlesen, und der Export nähme sie mit in die EXE.
	$GdIgnore = Join-Path $Arbeit '.gdignore'
	if (-not (Test-Path -LiteralPath $GdIgnore)) {
		New-Item -ItemType File -Path $GdIgnore | Out-Null
	}
} catch {
	Write-Host "Der Testordner lässt sich nicht leeren: $Arbeit"
	Write-Host "Läuft noch ein anderer Testlauf? ($($_.Exception.Message))"
	exit 2
}


# Startet einen Godot-Lauf und gibt Ausgabe, Exitcode und Laufzeit zurück.
# cmd.exe führt Standard- und Fehlerausgabe zusammen, damit Fehlermeldungen im
# Log an der Stelle stehen, an der sie aufgetreten sind.
function Start-GodotLauf([string]$Argumente) {
	$Start = New-Object System.Diagnostics.ProcessStartInfo
	$Start.FileName = $env:ComSpec
	$Start.Arguments = '/d /s /c ""' + $Godot + '" --headless --path . ' + $Argumente + ' 2>&1"'
	$Start.WorkingDirectory = $Projekt
	$Start.UseShellExecute = $false
	$Start.RedirectStandardOutput = $true
	$Start.StandardOutputEncoding = [System.Text.Encoding]::UTF8
	$Start.EnvironmentVariables['APPDATA'] = $Benutzer

	$Uhr = [System.Diagnostics.Stopwatch]::StartNew()
	$Prozess = [System.Diagnostics.Process]::Start($Start)
	$Lesen = $Prozess.StandardOutput.ReadToEndAsync()
	$Fertig = $Prozess.WaitForExit($ZeitlimitSekunden * 1000)
	if (-not $Fertig) {
		# Nur den eigenen Prozessbaum beenden (cmd, Godot-Konsole, Godot), nie
		# ein Godot, das sonst noch läuft.
		& $env:ComSpec /d /c "taskkill /PID $($Prozess.Id) /T /F >nul 2>&1"
		$Prozess.WaitForExit(10000) | Out-Null
	}
	$Text = ''
	if ($Lesen.Wait(10000)) {
		$Text = $Lesen.Result
	}
	$Uhr.Stop()
	$Code = -1
	if ($Fertig) {
		$Code = $Prozess.ExitCode
	}
	return New-Object PSObject -Property @{
		Text = $Text
		Exitcode = $Code
		Zeitlimit = (-not $Fertig)
		Sekunden = $Uhr.Elapsed.TotalSeconds
	}
}


Write-Host "Mapbound Depths: Testlauf, Anzahl Tests: $($Liste.Count) (nacheinander)"
Write-Host "Benutzerordner umgeleitet nach: $Benutzer"
if ($Ausgelassen.Count -gt 0) {
	Write-Host ("SCHNELL-LAUF: ausgelassen werden " + ($Ausgelassen -join ', ')) -ForegroundColor Yellow
}
Write-Host ''

$Utf8OhneBom = New-Object System.Text.UTF8Encoding($false)
$Bestanden = 0
$Rot = @()
$Gesamt = [System.Diagnostics.Stopwatch]::StartNew()
foreach ($Test in $Liste) {
	if ($Test -eq 'skript_check') {
		$Lauf = Start-GodotLauf 'res://scripts/dev/skript_check.tscn'
	} else {
		$Lauf = Start-GodotLauf "-s scripts/dev/${Test}_selftest.gd"
	}
	$LogDatei = Join-Path $Logs "$Test.log"
	[System.IO.File]::WriteAllText($LogDatei, $Lauf.Text, $Utf8OhneBom)

	# Bestanden nur mit "SELFTEST OK" UND ohne Skriptfehler: Ein Laufzeitfehler
	# bricht in GDScript nur die laufende Funktion ab, der Test liefe sonst
	# einfach weiter und meldete sich grün.
	$Zeilen = @($Lauf.Text -split "`r?`n")
	$Skriptfehler = @($Zeilen | Where-Object { $_ -cmatch 'SCRIPT ERROR|Parse Error' })
	$Gruende = @()
	if ($Lauf.Zeitlimit) {
		$Gruende += "Zeitlimit von $ZeitlimitSekunden s überschritten"
	}
	if (-not ($Lauf.Text -cmatch 'SELFTEST OK')) {
		$Gruende += 'kein SELFTEST OK'
	}
	if ($Skriptfehler.Count -gt 0) {
		$Gruende += "$($Skriptfehler.Count) Skriptfehler"
	}
	if ((-not $Lauf.Zeitlimit) -and $Lauf.Exitcode -ne 0) {
		$Gruende += "Exitcode $($Lauf.Exitcode)"
	}

	$Zeit = '{0,6:N1} s' -f $Lauf.Sekunden
	if ($Gruende.Count -eq 0) {
		$Bestanden += 1
		Write-Host ('{0,-22} OK      {1}' -f $Test, $Zeit) -ForegroundColor Green
	} else {
		$Rot += $Test
		Write-Host ('{0,-22} FEHLER  {1}  ({2})' -f $Test, $Zeit, ($Gruende -join ', ')) -ForegroundColor Red
		$Zeilen | Where-Object { $_ -cmatch 'FEHLER|FAIL|SCRIPT ERROR|Parse Error|nicht ok' } |
			Select-Object -First 8 | ForEach-Object { Write-Host "    $_" }
		Write-Host "    Log: $LogDatei"
	}
}
$Gesamt.Stop()

Write-Host ''
$Minuten = [int][Math]::Floor($Gesamt.Elapsed.TotalMinutes)
$Dauer = '{0}:{1:00} min' -f $Minuten, $Gesamt.Elapsed.Seconds
if ($Ausgelassen.Count -gt 0) {
	Write-Host ("SCHNELL-LAUF, kein vollständiger Testlauf: ausgelassen " + ($Ausgelassen -join ', ')) -ForegroundColor Yellow
}
if ($Rot.Count -eq 0) {
	Write-Host "ERGEBNIS: $Bestanden bestanden, 0 fehlgeschlagen ($Dauer)." -ForegroundColor Green
	Write-Host "Logs: $Logs"
	exit 0
}
Write-Host "ERGEBNIS: $Bestanden bestanden, $($Rot.Count) fehlgeschlagen ($Dauer)." -ForegroundColor Red
Write-Host ("Fehlgeschlagen: " + ($Rot -join ', '))
Write-Host "Logs: $Logs"
exit 1
