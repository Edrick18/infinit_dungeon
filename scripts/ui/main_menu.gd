extends Control
## Altes Hub (scenes/main.tscn) — seit 2026-11-09 nur noch eine Weiche. Alle
## Wege „zurück ins Menü“ (Titel » Fortsetzen, Spielstand laden, Kampf,
## Kartenlager, Werkstatt, Co-op …) landen hier und werden weitergeleitet:
##   ohne Helden » Taverne (den ersten Helden erstellen),
##   mit laufendem eigenem Dungeon » zurück in den Dungeon,
##   sonst » die begehbare Stadt — auch Co-op-Gäste (gemeinsamer Platz,
##   Gebäude mit dem eigenen Spielstand).
## Autosave und Lade-Hinweis übernehmen Stadt und Taverne. Die frühere
## Gast-Ansicht war nach der Umstellung nicht mehr erreichbar und ist entfernt
## (Prüfung 2026-11-09).

const TAVERN_SCENE := "res://scenes/hub/tavern.tscn"
const DUNGEON_SCENE := "res://scenes/dungeon/dungeon_scene.tscn"


## Wohin die Weiche führt. lauf = ein eigener Dungeon läuft
## (GameState.eigener_lauf_aktiv): Verlassen ist verlassen (Lutz 2026-11-12),
## einen Lauf gibt es nur IM Dungeon. Wer das Spiel dort beendet hat — oder
## einen alten Stand mit pausiertem Lauf lädt —, steht wieder im Dungeon statt
## mit offenem Lauf in der Stadt. Ein Co-op-Gast kommt auf den gemeinsamen
## Platz; sein eigener Lauf wartet, bis die Sitzung endet.
static func weiche_ziel(party_leer: bool, gast := false, lauf := false) -> String:
	if party_leer:
		return TAVERN_SCENE
	return DUNGEON_SCENE if lauf and not gast else StadtSzene.STADT_SCENE


func _ready() -> void:
	theme = UiTheme.get_theme()
	# Weiche ohne eigenen Übergang: die Blende, die hierher führte, läuft weiter.
	Blende.zu.call_deferred(weiche_ziel(GameState.party.is_empty(), Net.is_guest(),
		GameState.eigener_lauf_aktiv()), Blende.Art.OHNE)
