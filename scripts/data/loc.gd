class_name Loc
extends RefCounted
## Winzige Lokalisierungs-Schicht: Deutsch ist die Quellsprache, Englisch
## die erste Übersetzung (weitere später). Die Sprache liegt im GameState
## und wird gespeichert. Welche gilt, entscheidet sprache_waehlen().

static var language := "de"


## Sprache wechseln UND die Definitions-Caches leeren: Anzeigenamen werden
## beim Bibliotheks-Aufbau via pick() gebacken — nach dem Wechsel bauen die
## Bibliotheken frisch in der neuen Sprache. (Bereits erzeugte Inventar-Items
## schlagen ihre Namen über die IDs nach — ItemInstance.get_display_name.)
## Karten- und Skillnamen aus Pools/Vorlagen bauen sich beim Lesen in der
## aktuellen Sprache (DungeonCard.name_teile, Skill.name_key).
static func set_language(lang: String) -> void:
	language = lang
	BlockLibrary.reset_cache()
	ItemLibrary.reset_cache()
	EnemyLibrary.reset_cache()
	ConsumableLibrary.reset_cache()


## Sprache zu einem Locale des Systems ("de_DE", "de-AT", "en_US", "fr" …):
## Deutsch bleibt Deutsch, jede andere Sprache bekommt Englisch. Ein leeres
## Locale heißt, das System wurde nicht befragt (Selbsttests): Quellsprache.
static func sprache_aus_locale(locale: String) -> String:
	var kuerzel := locale.strip_edges().to_lower().replace("-", "_").get_slice("_", 0)
	return "de" if kuerzel.is_empty() or kuerzel == "de" else "en"


## Welche Sprache gilt: die ausdrückliche Wahl aus den Optionen vor der Sprache
## des Spielstands vor der Systemsprache ("" = nicht vorhanden). Wer schon
## gewählt oder gespielt hat, wechselt so nie die Sprache, nur weil sein
## System eine andere spricht.
static func sprache_waehlen(gewaehlt: String, spielstand: String, locale: String) -> String:
	if not gewaehlt.is_empty():
		return gewaehlt
	if not spielstand.is_empty():
		return spielstand
	return sprache_aus_locale(locale)


static func pick(de: String, en: String) -> String:
	return en if language == "en" else de


static func language_name() -> String:
	return "English" if language == "en" else "Deutsch"


## Dezimalzahl mit `stellen` Nachkommastellen: Komma im Deutschen, Punkt im
## Englischen (1,5 / 1.5).
static func zahl(wert: float, stellen := 1) -> String:
	var text := ("%." + str(maxi(0, stellen)) + "f") % wert
	return text if language == "en" else text.replace(".", ",")


## Ganze Zahl mit Tausendertrennung: Punkt im Deutschen, Komma im Englischen
## (17.252.250 / 17,252,250). Für Preise mit acht und mehr Stellen
## (Taverne-Training nach einer Wiedergeburt).
static func ganzzahl(wert: int) -> String:
	var ziffern := str(absi(wert))
	var trenner := "," if language == "en" else "."
	var text := ""
	while ziffern.length() > 3:
		text = trenner + ziffern.right(3) + text
		ziffern = ziffern.left(ziffern.length() - 3)
	return ("-" if wert < 0 else "") + ziffern + text


## Anzahl mit passendem Wort: anzahl(1, "Runde", "Runden", "round", "rounds")
## » „1 Runde“, anzahl(3, …) » „3 Runden“.
static func anzahl(n: int, de1: String, de_n: String, en1: String, en_n: String) -> String:
	var wort := pick(de1, en1) if n == 1 else pick(de_n, en_n)
	return "%d %s" % [n, wort]
