class_name BossBesonderheiten
extends RefCounted
## Boss-Besonderheiten (Lutz 2026-12-18, „Gegner und Boss-Mechaniken“): jeder
## Boss (außer Todesmeister und Dämonen-König, die laut Balance-Sim schon die
## härtesten sind) trägt ab Kartenstufe AB_STUFE EINE zusätzliche Besonderheit
## zu seiner Signatur. Die Karte legt sie über ihren Seed fest — dieselbe
## Karte hat immer denselben Boss. Vorab zeigt sich nichts: die Besonderheit
## wird im Kampf (Log) sichtbar und steht im Lexikon. Die Wirkung steckt in
## Battle (_boss_*).

const SCHILDPHASE := &"schildphase"    ## Phase 2 und 3 beginnen mit einem Schild
const ZIELMARKE := &"zielmarke"        ## je Phase ein markierter Held, +30 % Schaden auf ihn
const WUNDFENSTER := &"wundfenster"    ## nach der Entfesselung einen Zug lang +25 % Schaden
const LETZTE_KRAFT := &"letzte_kraft"  ## steht einmal mit 10 % HP wieder auf
const ALLE: Array[StringName] = [SCHILDPHASE, ZIELMARKE, WUNDFENSTER, LETZTE_KRAFT]

const AB_STUFE := 5
const OHNE: Array[StringName] = [&"todesmeister", &"demonenkonig"]

const SCHILD_PHASE2 := 0.08   ## Schild in Phase 2, Anteil der Max-HP
const SCHILD_PHASE3 := 0.05   ## Schild in Phase 3
const MARKE_FAKTOR := 1.25    ## Schaden des Bosses auf den Gemarkten
const FENSTER_FAKTOR := 1.25  ## erlittener Schaden im Wundfenster
const KRAFT_HP := 0.08        ## HP-Anteil beim Aufstehen
const KRAFT_ANGRIFF := 15     ## Stärken-Prozent (ATK_UP) danach


## Welche Besonderheit der Boss dieser Karte, Ebene und Art hat (leer: keine).
static func waehlen(karten_seed: int, ebene: int, archetype_id: StringName, tier: int) -> StringName:
	if tier < AB_STUFE or archetype_id in OHNE:
		return &""
	var w := RandomNumberGenerator.new()
	w.seed = WeltHash.mische([karten_seed, ebene, archetype_id, "boss_besonderheit"])
	return ALLE[w.randi_range(0, ALLE.size() - 1)]
