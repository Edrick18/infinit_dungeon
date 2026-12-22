class_name StandMigration
extends RefCounted
## Hebt Spielstände aus der Zeit der Dungeon-Karten (Speicherversion 1 und 2)
## auf Version 3: ein endloser Haupt-Dungeon, kein Kartenlager. Arbeitet nur auf
## den rohen Dictionaries aus der Datei, ohne Spielzustand, Autoloads und
## Zufall. GameState.stand_migrieren ruft migrieren() beim Laden, der
## SaveManager liest tiefste_ebene_aus_alt() für die Spielstand-Übersicht.
##
## Regeln:
##  • Die Datei bleibt bis zum nächsten Speichern alt und wird bis dahin bei
##    jedem Laden neu umgewandelt. Gleiche Daten ergeben deshalb immer
##    dasselbe, und die übergebenen Daten bleiben unverändert.
##  • Alles, was wegfällt, wird gutgeschrieben (Gold, Mini-Medaillen,
##    Einstiegsebene). Die Rohdaten der Karten bleiben als karten_alt liegen.
##  • Kein Wert wird ohne Typprüfung benutzt: JSON liefert Zahlen als float,
##    und eine fremde Form darf das Laden nicht mit einem Skriptfehler beenden.

const ZIEL_VERSION := 3

## Felder des Kartenlagers, die es ab Version 3 nicht mehr gibt.
const ALTE_FELDER := ["cards", "card_archive", "card_capacity", "storage_expansions"]

## Zahlen des Karten-Systems, wie sie zuletzt galten. Absichtlich Kopien: Die
## Umwandlung alter Stände darf sich nicht ändern, wenn sich das Spiel ändert.
## Beide Listen nach Enums.Rarity (COMMON … LEGENDARY).
const RARITAET_STUFEN := [0, 1, 1, 2, 2]
const RARITAET_GOLD := [1.0, 1.5, 2.0, 4.0, 8.0]
const KARTE_GOLD_BASIS := 30
const MEDAILLEN_SELTEN := 1  ## RARE und EPIC
const MEDAILLEN_LEGENDAER := 3  ## dazu 1 je besiegtem Legacy-Boss …
const LEGACY_DECKEL := 20  ## … bis zu dieser Zahl
const EBENEN_JE_STUFE := 3
const LAGER_GRUNDPLAETZE := 25
const LAGER_SCHRITT := 5
const ERWEITERUNG_GRUNDPREIS := 100
const ERWEITERUNG_AUFSCHLAG := 50

## So viele Stufen über dem Party-Schnitt zählen Karten, die nie gespielt wurden.
const ZUGANG_UEBER_PARTY := 5

## "ebenen_version" eines Laufs: Karten-Lauf mit endlosen Ebenen bzw. Lauf im
## Haupt-Dungeon. Ältere zählten die Ebenen anders. Neuere als LAUF_HAUPT
## (GameState.EBENEN_VERSION) laden genauso, 4 = feste Vorgaben für Ebene 5 und 14.
const LAUF_KARTE := 2
const LAUF_HAUPT := 3

## Gold ohne Feld "gold" (Standardwert in GameState.apply_save_dict): Die
## Gutschrift kommt dazu, statt den Standardwert zu ersetzen.
const START_GOLD := 150

## Grenzen gegen unsinnige Werte: Darüber liefe das Wachstum (Scaling.factor)
## über und aus der Gutschrift würde ein Abzug. GANZ_MAX ist die größte Zahl,
## die im JSON-Spielstand exakt bleibt (2^53).
const STUFE_MAX := 600
const EBENE_MAX := 999999
const ERWEITERUNGEN_MAX := 1000
const GANZ_MAX := 9007199254740992


## Stammt der Stand aus der Zeit vor dem Haupt-Dungeon? (Ohne Versionsfeld: ja.)
static func braucht_migration(data: Dictionary) -> bool:
	return _ganz(data.get("version"), 1) < ZIEL_VERSION


## Umgewandelte tiefe Kopie. Ein Stand ab Version 3 kommt unverändert zurück.
## "_migration" berichtet, was geschehen ist (nur für GameState, wird nie
## gespeichert): "karten" (Anzahl aus Lager und Archiv), "gold" (für Karten),
## "erstattung" (Gold für Lager-Erweiterungen), "medaillen", "tiefste_ebene",
## "lauf_beendet", "auftraege_gewandelt", "heilen" (Party nach dem Laden heilen,
## wie beim Verlassen eines Dungeons).
static func migrieren(data: Dictionary) -> Dictionary:
	var neu := data.duplicate(true)
	if not braucht_migration(data):
		return neu
	# Erst alles aus den alten Daten ablesen, dann die alten Felder entfernen.
	var schnitt := _party_schnitt(data)
	var tiefste := tiefste_ebene_aus_alt(data)
	var chronik := _chronik(data, tiefste)
	var karten := _karten(data)
	var gold := 0
	var medaillen := 0
	for karte: Dictionary in karten:
		gold += karte_in_gold(karte)
		medaillen += karte_in_medaillen(karte)
	var erstattung := _erstattung(data, schnitt)

	if gold + erstattung > 0:
		neu["gold"] = mini(GANZ_MAX, _ganz(data.get("gold"), START_GOLD) + gold + erstattung)
	if medaillen > 0:
		var bisher := maxi(0, _ganz(data.get("medals")))
		neu["medals"] = bisher + medaillen
		# Alte Stände ohne die Summe: mindestens die vorhandenen zählen als gesammelt.
		neu["medaillen_gesamt"] = maxi(bisher, _ganz(data.get("medaillen_gesamt"))) + medaillen
	neu["tiefste_ebene"] = tiefste
	neu["chronik"] = chronik
	var gewandelt := _auftraege_wandeln(neu, schnitt)
	var beendet := _lauf_beenden(neu)
	_karten_ablegen(neu)
	neu["version"] = ZIEL_VERSION
	neu["_migration"] = {
		"karten": karten.size(),
		"gold": gold,
		"medaillen": medaillen,
		"erstattung": erstattung,
		"tiefste_ebene": tiefste,
		"lauf_beendet": beendet,
		"auftraege_gewandelt": gewandelt,
		"heilen": beendet,
	}
	return neu


## Tiefste Einstiegsebene (0-basiert, Vielfaches von 3) eines alten Stands.
## Maßstab ist die Gegnerstufe: Was die Party schon besiegt hat und ihr eigener
## Schnitt zählen voll, ungespielte Karten nur bis knapp über den Schnitt. Ein
## neuer Stand liefert seinen gespeicherten Wert.
static func tiefste_ebene_aus_alt(data: Dictionary) -> int:
	var vorhanden := clampi(_ganz(data.get("tiefste_ebene")), 0, EBENE_MAX)
	if not braucht_migration(data):
		return vorhanden
	var party := _party_schnitt(data)
	var bewiesen := 0
	var zugang := 0
	for karte: Dictionary in _karten(data):
		var fortschritt := _ganz(karte.get("fortschritt_ebene"))
		var stufe := _gegnerstufe(karte, fortschritt)
		zugang = maxi(zugang, stufe)
		if _ganz(karte.get("times_completed")) > 0 or fortschritt > 0:
			bewiesen = maxi(bewiesen, stufe)
	var chronik := _objekt(data.get("chronik"))
	bewiesen = maxi(bewiesen, _ganz(chronik.get("hoechste_stufe")))
	var letzter := _objekt(data.get("letzter_lauf"))
	if str(letzter.get("ausgang")) == "sieg":
		bewiesen = maxi(bewiesen, _ganz(letzter.get("stufe")))
	var stufe_ref := maxi(maxi(bewiesen, party), mini(zugang, party + ZUGANG_UEBER_PARTY))
	var ebene := HauptDungeon.ebene_fuer_stufe(mini(STUFE_MAX, stufe_ref))
	# Der laufende Karten-Lauf zählt für sich: Seine Karte muss nicht im Lager
	# liegen (Streifzug), und sein Stand steht nur im Lauf.
	var lauf_stufe := _lauf_stufe(_objekt(data.get("current_run")))
	if lauf_stufe > 0:
		ebene = maxi(ebene, HauptDungeon.ebene_fuer_stufe(lauf_stufe))
	return maxi(ebene, _auf_einstieg(vorhanden))


## Gold für eine alte Karte (Rohdaten).
static func karte_in_gold(karten_dict: Dictionary) -> int:
	var wert := Scaling.gold_preis(KARTE_GOLD_BASIS, _stufe(karten_dict.get("tier")))
	return roundi(wert * float(RARITAET_GOLD[_wertklasse(karten_dict)]))


## Mini-Medaillen für eine alte Karte (Rohdaten). Legendäre Karten trugen den
## Fortschritt des Legacy-Bosses in times_completed.
static func karte_in_medaillen(karten_dict: Dictionary) -> int:
	match _wertklasse(karten_dict):
		Enums.Rarity.RARE, Enums.Rarity.EPIC:
			return MEDAILLEN_SELTEN
		Enums.Rarity.LEGENDARY:
			return MEDAILLEN_LEGENDAER + clampi(_ganz(karten_dict.get("times_completed")), 0, LEGACY_DECKEL)
	return 0


# --- Ablesen --------------------------------------------------------------------

## Alle Karten aus Lager und Archiv (Rohdaten).
static func _karten(data: Dictionary) -> Array:
	return _objekte(data.get("cards")) + _objekte(data.get("card_archive"))


## Gerundeter Schnitt der Heldenlevel (Rechnung wie GameState.average_party_level).
static func _party_schnitt(data: Dictionary) -> int:
	var helden := _objekte(data.get("party"))
	if helden.is_empty():
		return 1
	var summe := 0
	for held: Dictionary in helden:
		summe += _stufe(held.get("level"))
	return maxi(1, roundi(float(summe) / helden.size()))


## Gegnerstufe einer Karte auf der Ebene `ebene`, wie das alte Spiel sie
## rechnete: Kartenstufe, Raritätsbonus, +1 je drei Ebenen.
static func _gegnerstufe(karte: Dictionary, ebene: int) -> int:
	@warning_ignore("integer_division")
	var tiefe := clampi(ebene, 0, EBENE_MAX) / EBENEN_JE_STUFE
	return mini(STUFE_MAX, _stufe(karte.get("tier")) + int(RARITAET_STUFEN[_raritaet(karte)]) + tiefe)


## Gegnerstufe, bis zu der ein laufender Karten-Lauf gekommen ist (0 = zählt
## nicht). Nach dem Boss der Ebene gilt schon die Ebene darunter.
static func _lauf_stufe(lauf: Dictionary) -> int:
	if _lauf_version(lauf) != LAUF_KARTE or not lauf.get("card") is Dictionary:
		return 0
	var ebene := _ganz(lauf.get("floor"))
	if _ja(lauf.get("boss_defeated")):
		ebene += 1
	return _gegnerstufe(lauf["card"], ebene)


static func _lauf_version(lauf: Dictionary) -> int:
	return _ganz(lauf.get("ebenen_version"), 1)


static func _raritaet(karte: Dictionary) -> int:
	var raritaet := _ganz(karte.get("card_rarity"))
	return raritaet if raritaet >= 0 and raritaet < RARITAET_STUFEN.size() else 0


## Rarität für die Gutschrift. Legendäre Karten aus der Zeit vor den
## Karten-Raritäten tragen nur das Merkmal "legendary".
static func _wertklasse(karte: Dictionary) -> int:
	return int(Enums.Rarity.LEGENDARY) if _ja(karte.get("legendary")) else _raritaet(karte)


## Gold für gekaufte Lager-Erweiterungen, zu Preisen des heutigen Party-Schnitts.
static func _erstattung(data: Dictionary, schnitt: int) -> int:
	var anzahl := 0
	if _ist_zahl(data.get("storage_expansions")):
		anzahl = _ganz(data["storage_expansions"])
	else:
		@warning_ignore("integer_division")
		anzahl = (_ganz(data.get("card_capacity"), LAGER_GRUNDPLAETZE) - LAGER_GRUNDPLAETZE) / LAGER_SCHRITT
	var summe := 0
	for i in clampi(anzahl, 0, ERWEITERUNGEN_MAX):
		summe += ERWEITERUNG_GRUNDPREIS + ERWEITERUNG_AUFSCHLAG * i
	return roundi(summe * Scaling.factor(schnitt))


## Chronik mit den Zählern des Haupt-Dungeons. Version-1-Stände haben oft noch
## keine: Sie entsteht aus den Abschlüssen der Karten und den Wiedergeburten.
static func _chronik(data: Dictionary, tiefste: int) -> Dictionary:
	var chronik := {}
	if data.get("chronik") is Dictionary:
		chronik = (data["chronik"] as Dictionary).duplicate(true)
	else:
		var abschluesse := 0
		var hoechste := 0
		for karte: Dictionary in _karten(data):
			var anzahl := maxi(0, _ganz(karte.get("times_completed")))
			abschluesse += anzahl
			if anzahl > 0:
				hoechste = maxi(hoechste, _stufe(karte.get("tier")))
		var wiedergeburten := 0
		for held: Dictionary in _objekte(data.get("party")) + _objekte(data.get("reserve")):
			wiedergeburten += maxi(0, _ganz(held.get("rebirths")))
		chronik = {"dungeons": abschluesse, "bosse": abschluesse, "hoechste_stufe": hoechste,
			"wiedergeburten": wiedergeburten}
	chronik["hoechste_ebene"] = maxi(_ganz(chronik.get("hoechste_ebene")), tiefste + 1)
	chronik["portale"] = maxi(0, _ganz(chronik.get("portale")))
	return chronik


# --- Umformen (ändern `neu`) ----------------------------------------------------

## Aufträge mit Wunschkarte als Belohnung zahlen Gold. Art, Ziel und Fortschritt
## bleiben: Ein erfüllter Auftrag bleibt erfüllt. Gibt die Anzahl zurück.
static func _auftraege_wandeln(neu: Dictionary, schnitt: int) -> int:
	var anzahl := 0
	for auftrag: Dictionary in _objekte(neu.get("merchant_orders")):
		if str(_objekt(auftrag.get("reward")).get("kind")) == "card":
			auftrag["reward"] = {"kind": "gold", "gold": MerchantOrders.karte_in_gold(schnitt)}
			anzahl += 1
	return anzahl


## Beendet einen laufenden Karten-Lauf und hält ihn als letzten Lauf fest.
## Läufe aus der Zeit vor den endlosen Ebenen werden nur verworfen (das tat
## schon das alte Spiel). true, wenn ein Lauf beendet wurde.
static func _lauf_beenden(neu: Dictionary) -> bool:
	var lauf := _objekt(neu.get("current_run"))
	if lauf.is_empty() or _lauf_version(lauf) >= LAUF_HAUPT:
		return false
	if _lauf_version(lauf) == LAUF_KARTE:
		var bilanz := _objekt(lauf.get("bilanz"))
		if bilanz.has("items") and not bilanz["items"] is Dictionary:
			bilanz.erase("items")
		neu["letzter_lauf"] = {
			"einstieg": 1,
			"ebene": clampi(_ganz(lauf.get("floor")), 0, EBENE_MAX) + 1,
			"ausgang": "abbruch",
			"serie": maxi(0, _ganz(lauf.get("serie"))),
			"bilanz": bilanz,
			"ende_s": float(neu["playtime_s"]) if _ist_zahl(neu.get("playtime_s")) else 0.0,
			"portale": 0,
		}
	neu["current_run"] = {}
	return true


## Rohdaten der Karten nach karten_alt, danach fallen die alten Felder weg.
static func _karten_ablegen(neu: Dictionary) -> void:
	for paar in [["cards", "karten_alt"], ["card_archive", "karten_alt_archiv"]]:
		if neu.has(paar[0]):
			neu[paar[1]] = _objekte(neu.get(paar[1])) + _objekte(neu[paar[0]])
	for feld in ALTE_FELDER:
		neu.erase(feld)


# --- Typprüfung -------------------------------------------------------------------

static func _ist_zahl(wert: Variant) -> bool:
	return wert is int or (wert is float and is_finite(wert))


## Ganze Zahl aus einem Rohwert; alles andere (Text, null, Liste) liest `sonst`.
static func _ganz(wert: Variant, sonst := 0) -> int:
	if not _ist_zahl(wert):
		return sonst
	return int(clampf(float(wert), -float(GANZ_MAX), float(GANZ_MAX)))


## Stufe bzw. Level aus einem Rohwert, immer 1 bis STUFE_MAX.
static func _stufe(wert: Variant) -> int:
	return clampi(_ganz(wert, 1), 1, STUFE_MAX)


static func _ja(wert: Variant) -> bool:
	return wert is bool and wert


## Dictionary oder leer.
static func _objekt(wert: Variant) -> Dictionary:
	if wert is Dictionary:
		return wert
	return {}


## Die Dictionaries einer Liste (dieselben Objekte), alles andere fällt weg.
static func _objekte(wert: Variant) -> Array:
	var liste: Array = []
	if wert is Array:
		for eintrag: Variant in wert:
			if eintrag is Dictionary:
				liste.append(eintrag)
	return liste


## Nächste Einstiegsebene ab `ebene` (Vielfaches von 3, nie darunter).
static func _auf_einstieg(ebene: int) -> int:
	@warning_ignore("integer_division")
	return (ebene + EBENEN_JE_STUFE - 1) / EBENEN_JE_STUFE * EBENEN_JE_STUFE
