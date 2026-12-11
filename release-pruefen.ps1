# Prüft die fertige Release-EXE am Inhalt: Sie darf weder die KI-Brücke noch
# Entwicklerwerkzeuge enthalten. Die Selbsttests lesen nur den Ausschlussfilter
# in export_presets.cfg; hier zählt, was wirklich im gebauten Paket liegt.
#
#   release-pruefen.ps1                  prüft build\MapboundDepths.exe
#   release-pruefen.ps1 -Datei <Pfad>    prüft eine andere EXE oder .pck
#
# Gesucht wird nach Dateipfaden im eingebetteten Paket (liest nur, startet die
# EXE nicht). Exitcode: 0 = sauber, 1 = Fund oder Pflichteintrag fehlt,
# 2 = Datei nicht lesbar.
param(
	[string]$Datei = ''
)

$ErrorActionPreference = 'Stop'

$Projekt = Split-Path -Parent $MyInvocation.MyCommand.Path
if ($Datei -eq '') {
	$Datei = Join-Path $Projekt 'build\MapboundDepths.exe'
}

# Darf im Paket nicht vorkommen: Entwicklerordner, KI-Brücke, Prüf- und Schauwerkzeuge.
$Verboten = @(
	'scripts/dev/', 'ki_bruecke', '_selftest', 'fehler_waechter', 'balance_sim',
	'stil_showcase', 'contact_sheet', 'pruefstand', 'layout_pruefung', 'icon_befund',
	'dungeon_shot'
)
# Muss vorkommen. Gegenprobe: Wäre das Paket eines Tages verschlüsselt oder
# gepackt, fände die Suche gar nichts mehr und die Verbotsliste wäre wertlos.
$Pflicht = @('autoload/game_state', 'scenes/title.tscn', 'scripts/combat/battle')

if (-not (Test-Path -LiteralPath $Datei)) {
	Write-Host "Datei nicht gefunden: $Datei"
	exit 2
}

Write-Host "Release-Prüfung: $Datei"
# Latin-1 bildet jedes Byte auf genau ein Zeichen ab: so lässt sich die
# Binärdatei als Text durchsuchen, ohne dass Bytes verloren gehen.
$Bytes = [System.IO.File]::ReadAllBytes($Datei)
$Inhalt = [System.Text.Encoding]::GetEncoding(28591).GetString($Bytes)
$Bytes = $null


# Alle Fundstellen eines Suchtexts (Groß-/Kleinschreibung genau).
function Find-Stellen([string]$Suchtext) {
	$Stellen = @()
	$Ab = 0
	while ($true) {
		$Pos = $Inhalt.IndexOf($Suchtext, $Ab, [System.StringComparison]::Ordinal)
		if ($Pos -lt 0) {
			break
		}
		$Stellen += $Pos
		$Ab = $Pos + $Suchtext.Length
	}
	return ,$Stellen
}


# Der lesbare Text rund um eine Fundstelle (meist der ganze Dateipfad).
function Get-Umfeld([int]$Pos, [int]$Laenge) {
	$Von = $Pos
	while ($Von -gt 0 -and ($Pos - $Von) -lt 80 -and [int]$Inhalt[$Von - 1] -ge 33 -and [int]$Inhalt[$Von - 1] -le 126) {
		$Von -= 1
	}
	$Bis = $Pos + $Laenge
	while ($Bis -lt $Inhalt.Length -and ($Bis - $Pos) -lt 80 -and [int]$Inhalt[$Bis] -ge 33 -and [int]$Inhalt[$Bis] -le 126) {
		$Bis += 1
	}
	return $Inhalt.Substring($Von, $Bis - $Von)
}


$Fehler = 0
$VerbotenGefunden = $false
$PflichtFehlt = $false
foreach ($Suchtext in $Verboten) {
	$Stellen = Find-Stellen $Suchtext
	if ($Stellen.Count -eq 0) {
		Write-Host ("  ok      verboten  {0,-22} 0 Treffer" -f $Suchtext)
		continue
	}
	$Fehler += 1
	$VerbotenGefunden = $true
	Write-Host ("  FEHLER  verboten  {0,-22} {1} Treffer" -f $Suchtext, $Stellen.Count) -ForegroundColor Red
	$Stellen | ForEach-Object { Get-Umfeld $_ $Suchtext.Length } | Select-Object -Unique |
		Select-Object -First 4 | ForEach-Object { Write-Host "            $_" }
}
foreach ($Suchtext in $Pflicht) {
	$Stellen = Find-Stellen $Suchtext
	if ($Stellen.Count -gt 0) {
		Write-Host ("  ok      Pflicht   {0,-22} {1} Treffer" -f $Suchtext, $Stellen.Count)
		continue
	}
	$Fehler += 1
	$PflichtFehlt = $true
	Write-Host ("  FEHLER  Pflicht   {0,-22} fehlt" -f $Suchtext) -ForegroundColor Red
}

Write-Host ''
if ($Fehler -eq 0) {
	Write-Host 'ERGEBNIS: Release sauber (keine Entwicklerwerkzeuge, Spielinhalt vorhanden).' -ForegroundColor Green
	exit 0
}
Write-Host "ERGEBNIS: Release NICHT in Ordnung (Befunde: $Fehler). Diese EXE nicht weitergeben." -ForegroundColor Red
if ($VerbotenGefunden) {
	Write-Host 'Verbotene Treffer: Ausschlussfilter in export_presets.cfg prüfen.'
}
if ($PflichtFehlt) {
	Write-Host 'Fehlende Pflichteinträge: Das Paket ist nicht durchsuchbar oder unvollständig.'
}
exit 1
