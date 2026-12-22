class_name MedaillenStufen
extends RefCounted
## Medaillen-Stufen (Design-Review 2026-10-17, DQ-Medaillenmann): wer
## insgesamt genug Mini-Medaillen GESAMMELT hat (Ausgeben zählt nicht
## dagegen), holt beim Händler feste Belohnungen ab — eine je Stufe.

## [Schwelle, Belohnung] — nach der letzten alle DANACH_ALLE eine Regelrune.
## Der Index steht im Spielstand (GameState.medaillen_stufen): Reihenfolge und
## Schwellen nicht umstellen.
const STUFEN := [
	[5, &"goldbeutel"], [10, &"rune_episch"], [20, &"materialbuendel"], [30, &"rune_regel"],
	[50, &"rune_legendaer"], [75, &"goldbeutel"], [100, &"rune_regel"],
]
const DANACH_ALLE := 50
const GOLDBEUTEL_BASIS := 60  ## Grundwert für Scaling.gold_preis
const BUENDEL_MENGE := 5


static func schwelle(index: int) -> int:
	if index < STUFEN.size():
		return int(STUFEN[index][0])
	return int(STUFEN.back()[0]) + DANACH_ALLE * (index - STUFEN.size() + 1)


static func belohnung(index: int) -> StringName:
	if index < STUFEN.size():
		return STUFEN[index][1]
	return &"rune_regel"


## Gold eines Goldbeutels auf diesem Party-Schnitt.
static func gold_betrag(level: int) -> int:
	return Scaling.gold_preis(GOLDBEUTEL_BASIS, maxi(1, level))


## Material eines Materialbündels: das erste der höchsten Werkstoff-Stufe auf
## diesem Party-Schnitt, in der Reihenfolge der Bibliothek (Runen und Splitter
## zählen nicht).
static func buendel_material(level: int) -> StringName:
	var stufe := MaterialLibrary.stufe_fuer_karte(maxi(1, level))
	for id: StringName in MaterialLibrary.MATERIALS:
		if MaterialLibrary.stufe(id) == stufe and MaterialLibrary.art(id) not in [&"rune", &"splitter"]:
			return id
	return &"eisenerz"


## Belohnungstext; mit level (Party-Schnitt) nennen Goldbeutel und
## Materialbündel ihren Inhalt.
static func text(art: StringName, level := 0) -> String:
	match art:
		&"goldbeutel":
			if level <= 0:
				return Loc.pick("Goldbeutel", "Bag of gold")
			return Loc.pick("%s Gold", "%s gold") % Loc.ganzzahl(gold_betrag(level))
		&"materialbuendel":
			if level <= 0:
				return Loc.pick("Materialbündel", "Material bundle")
			return "%d× %s" % [BUENDEL_MENGE, MaterialLibrary.display_name(buendel_material(level))]
	return MaterialLibrary.display_name(art)


static func abholbar(gesamt: int, abgeholt: int) -> bool:
	return gesamt >= schwelle(abgeholt)


## Holt die nächste Stufe ab (state = GameState). Gibt den Belohnungstext
## zurück, leer wenn noch nicht erreicht.
static func abholen(state: Node) -> String:
	var index: int = state.medaillen_stufen
	if not abholbar(state.medaillen_gesamt, index):
		return ""
	var art := belohnung(index)
	var level: int = state.average_party_level()
	match art:
		&"goldbeutel":
			state.gold += gold_betrag(level)
		&"materialbuendel":
			state.add_material(buendel_material(level), BUENDEL_MENGE)
		_:
			state.add_material(art, 1)
	state.medaillen_stufen = index + 1
	return text(art, level)
