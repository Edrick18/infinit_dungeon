class_name SaveManager
extends RefCounted
## Rohe Datei-I/O fürs Speichern: JSON nach user://savegame*.json.
## Kennt vom Spielzustand nur das Dateiformat (VERSION, FELD_FORM) — den
## Inhalt übernimmt GameState (to_save_dict()/apply_save_dict()), damit sich
## beides unabhängig testen lässt.
##
## Mehrere Spielstände: Slot 1 = der klassische Pfad (alte Stände laufen
## unverändert weiter), Slot 2+ bekommen eigene Dateien. Welcher Slot aktiv
## ist, merken sich die Einstellungen (Settings.save_slot).
##
## Atomar: save() schreibt erst nach <pfad>.tmp, legt den letzten lesbaren
## Stand als <pfad>.bak ab und benennt dann um. Ist die Hauptdatei unlesbar,
## lädt lesen() die Sicherung; eine unlesbare Hauptdatei ohne Sicherung
## gilt als DEFEKT (nie als leer) und wird vor dem Überschreiben nach
## <pfad>.defekt verschoben. Dasselbe gilt für gültiges JSON in falscher Form
## (form_fehler): apply_save_dict bräche daran mittendrin ab, und der halb
## geladene Zustand überschriebe die Datei. Ein Stand aus einer neueren
## Spielversion ist ZU_NEU: Er wird weder geladen noch überschrieben.
##
## Ein Stand aus einer älteren Speicherversion wird vor dem ersten
## Überschreiben als <pfad>.v<version>.sicherung aufgehoben (nur echte Slots):
## Die .bak hält ihn nur bis zum übernächsten Speichern. Ohne diese Kopie
## schreibt save() nicht. delete_save() lässt sie liegen.

const SAVE_PATH := "user://savegame.json"
const SLOT_COUNT := 5

## Version des Dateiformats ("version" im Spielstand). Erhöhen, sobald ein
## älteres Spiel den Stand nicht mehr ohne Verlust lesen könnte; ältere
## Stände hebt GameState.stand_migrieren() auf die aktuelle Form.
## 2: Helden-Inventare (Feld "items" je Held). Ein Spiel der Version 1 ließe
## das Feld beim Speichern fallen — die Tränke in den Inventaren wären weg.
## 3: ein Haupt-Dungeon statt Karten (Felder "tiefste_ebene", "echo",
## "karten_alt"); die Umwandlung steht in StandMigration.
## Weiter 3 trotz des Feldes "grosse_bosse": Ein Spiel von davor ließe es beim
## Speichern weg, dann zählen die großen Bosse mit Namen wieder als offen.
## Ebenso "essenzen_verbraucht" (dann sind verbrauchte Essenzen wieder frei) und
## die Schmiede-Felder je Gegenstand ("gezielt", "gemacht", "hebungen", "herkunft",
## "essenz": Der Gegenstand bleibt, nur diese Angaben fehlen).
## Ebenso "boss_wahlen": Ein Spiel von davor verliert beim Speichern die offenen
## Wahlen nach ersten Siegen, sonst nichts.
const VERSION := 3

## Zustände von lesen().
const LEER := "leer"
const LESBAR := "lesbar"
const SICHERUNG := "sicherung"
const DEFEKT := "defekt"
const ZU_NEU := "zu_neu"
## In diesen Zuständen wird der Slot nicht geladen und nicht überschrieben.
const GESPERRT := [DEFEKT, ZU_NEU]

## Formen für FELD_FORM.
const ZAHL := "zahl"
const TEXT := "text"
const LISTE := "liste"  ## Array, Inhalt beliebig
const TEXTE := "texte"  ## Array aus Texten
const OBJEKTE := "objekte"  ## Array aus Dictionaries
const OBJEKT := "objekt"  ## Dictionary, Inhalt beliebig
const ZAHLEN := "zahlen"  ## Dictionary mit Zahlen als Werten
const LISTEN := "listen"  ## Dictionary mit Arrays als Werten

## Erwartete Form der Hauptfelder (alle Felder aus GameState.to_save_dict).
## Geprüft werden nur Typen: Ein fehlendes Feld ist erlaubt (ältere Stände,
## apply_save_dict füllt Standardwerte), ein hier unbekanntes Feld ebenso.
const FELD_FORM := {
	"version": ZAHL,
	"gold": ZAHL,
	"researched": TEXTE,
	"party": OBJEKTE,
	"reserve": OBJEKTE,
	"inventory": OBJEKTE,
	"beute_warteliste": OBJEKTE,
	"funde": TEXTE,
	"consumables": ZAHLEN,
	"materials": ZAHLEN,
	"tiefste_ebene": ZAHL,
	"echo": OBJEKT,
	"grosse_bosse": OBJEKT,
	"essenzen_verbraucht": OBJEKT,
	"boss_wahlen": OBJEKTE,
	"karten_alt": OBJEKTE,
	"karten_alt_archiv": OBJEKTE,
	# Nur in Ständen bis Version 2 (Eingabe der Migration).
	"cards": OBJEKTE,
	"card_capacity": ZAHL,
	"card_archive": OBJEKTE,
	"storage_expansions": ZAHL,
	"merchant_orders": OBJEKTE,
	"language": TEXT,
	"bestiary": ZAHLEN,
	"element_wissen": LISTEN,
	"eigenheit_wissen": TEXTE,
	"medals": ZAHL,
	"medaillen_gesamt": ZAHL,
	"medaillen_stufen": ZAHL,
	"bestiarium_stufen": ZAHL,
	"farben_frei": TEXTE,
	"chronik": ZAHLEN,
	"hints_seen": LISTE,
	"saved_at": TEXT,
	"playtime_s": ZAHL,
	"current_run": OBJEKT,
	"letzter_lauf": OBJEKT,
}

static var active_slot := 1
## Pfad » Fingerabdruck (Änderungszeit, Größe) der Hauptdatei, als sie
## zuletzt nachweislich lesbar war. Spart das erneute Parsen vor jedem
## Speichern; wurde die Datei inzwischen von außen geändert, wird wieder
## geprüft (sonst landete eine kaputte Datei als .bak über der Sicherung).
static var _lesbar := {}
## Pfad » Fingerabdruck der Hauptdatei nach dem letzten eigenen Speichern:
## Solange er stimmt, liegt dort kein älterer Stand (_altstand_sichern).
static var _ohne_altstand := {}


static func path_for_slot(slot: int) -> String:
	return SAVE_PATH if slot <= 1 else "user://savegame_slot%d.json" % slot


static func active_path() -> String:
	return path_for_slot(active_slot)


## Kurzinfo eines Slots für die Spielstand-Übersicht (leerer Dict = leer).
## Eine vorhandene, aber nicht ladbare Datei liefert {"defekt": true}, ein
## Stand aus einer neueren Spielversion dazu "zu_neu": true; aus der
## Sicherung gelesene Stände tragen "sicherung": true.
static func slot_info(slot: int) -> Dictionary:
	return info_aus_pfad(path_for_slot(slot))


## slot_info für einen beliebigen Pfad (Selbsttests nutzen eigene Pfade).
static func info_aus_pfad(path: String) -> Dictionary:
	var ergebnis := lesen(path)
	if ergebnis["zustand"] == ZU_NEU:
		return {"defekt": true, "zu_neu": true}
	if ergebnis["zustand"] == DEFEKT:
		return {"defekt": true}
	var data: Dictionary = ergebnis["daten"]
	if data.is_empty():
		return {}
	var hero_parts: Array[String] = []
	for member_data in data.get("party", []):
		hero_parts.append("%s (Lv %d)" % [member_data.get("name", "?"),
			int(member_data.get("level", 1))])
	return {
		"heroes": ", ".join(hero_parts),
		"party": data.get("party", []),  # für die Porträts der Slot-Liste
		"reserve_count": data.get("reserve", []).size(),
		"gold": int(data.get("gold", 0)),
		"tiefste_ebene": StandMigration.tiefste_ebene_aus_alt(data) if StandMigration.braucht_migration(data)
			else maxi(0, int(data.get("tiefste_ebene", 0))),
		"cards": data.get("cards", []).size(),  # nur alte Stände, sonst 0
		"saved_at": String(data.get("saved_at", "")),
		"playtime_s": float(data.get("playtime_s", 0.0)),
		"sicherung": ergebnis["zustand"] == SICHERUNG,
	}


## path ist überschreibbar, damit Tests einen eigenen Pfad nutzen können
## statt den echten Spielstand des Spielers zu überschreiben.
static func has_save(path: String = SAVE_PATH) -> bool:
	return FileAccess.file_exists(path)


## Schreibt atomar: <pfad>.tmp » alte Hauptdatei wird <pfad>.bak (nur wenn
## ladbar; sonst <pfad>.defekt) » .tmp wird zur Hauptdatei. false, wenn ein
## älterer Stand nicht vorher gesichert werden konnte: Dann bleibt alles liegen.
static func save(data: Dictionary, path: String = SAVE_PATH) -> bool:
	# Vor der .tmp: Nach einem Abbruch beim Umbenennen ist sie der alte Stand.
	if not _altstand_sichern(path):
		return false
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "  "))
	var fehler := file.get_error()
	file.close()
	if fehler != OK or _lies_datei(tmp) == null:
		DirAccess.remove_absolute(tmp)
		return false
	if has_save(path):
		var ablage := path + ".bak"
		if not _bekannt_lesbar(path) and _lies_ladbar(path) == null:
			ablage = path + ".defekt"  # nicht ladbar: aufheben, die Sicherung bleibt
		if FileAccess.file_exists(ablage):
			DirAccess.remove_absolute(ablage)
		if DirAccess.rename_absolute(path, ablage) != OK:
			DirAccess.remove_absolute(tmp)
			return false
	if DirAccess.rename_absolute(tmp, path) != OK:
		return false
	_lesbar[path] = _fingerabdruck(path)
	_ohne_altstand[path] = _lesbar[path]
	return true


## Hebt den Stand auf, den lesen() laden würde, wenn er aus einer älteren
## Speicherversion stammt: Hauptdatei, ohne sie die .tmp, sonst die .bak (auch
## bei einer defekten Hauptdatei — das zweite Speichern ersetzt die .bak).
## Nur für die Slots des Spielers, nicht für Test- und Dev-Pfade.
## false = nötig, aber misslungen.
static func _altstand_sichern(path: String) -> bool:
	if not _ist_spieler_slot(path):
		return true
	if _ohne_altstand.has(path) and _ohne_altstand[path] == _fingerabdruck(path):
		return true
	var quellen: Array[String] = [path if has_save(path) else path + ".tmp", path + ".bak"]
	for quelle in quellen:
		var data: Variant = _lies_ladbar(quelle)
		if not data is Dictionary:
			continue
		var version := int((data as Dictionary).get("version", 1))
		if version < VERSION:
			return _sicherung_anlegen(quelle, "%s.v%d" % [path, version])
	return true


static func _ist_spieler_slot(path: String) -> bool:
	for slot in range(1, SLOT_COUNT + 1):
		if path == path_for_slot(slot):
			return true
	return false


## Kopiert quelle nach <basis>.sicherung und prüft die Kopie. Liegt dort schon
## derselbe Inhalt, ist nichts zu tun; ein anderer (früher gesicherter) Stand
## bleibt, die neue Kopie heißt dann <basis>.2.sicherung und so weiter.
static func _sicherung_anlegen(quelle: String, basis: String) -> bool:
	var summe := FileAccess.get_sha256(quelle)
	if summe.is_empty():
		return false
	var ziel := basis + ".sicherung"
	var nummer := 2
	while FileAccess.file_exists(ziel):
		if FileAccess.get_sha256(ziel) == summe:
			return true
		ziel = "%s.%d.sicherung" % [basis, nummer]
		nummer += 1
	# Erst unter anderem Namen: Ein Abbruch hinterlässt keine halbe Sicherung.
	var roh := ziel + ".tmp"
	if DirAccess.copy_absolute(quelle, roh) == OK and FileAccess.get_sha256(roh) == summe \
			and DirAccess.rename_absolute(roh, ziel) == OK:
		return true
	if FileAccess.file_exists(roh):
		DirAccess.remove_absolute(roh)
	return false


## [Änderungszeit, Größe] einer Datei (leer, wenn sie fehlt).
static func _fingerabdruck(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return []
	var groesse := file.get_length()
	file.close()
	return [FileAccess.get_modified_time(path), groesse]


## War die Hauptdatei zuletzt lesbar und ist seitdem unverändert?
static func _bekannt_lesbar(path: String) -> bool:
	return _lesbar.has(path) and _lesbar[path] == _fingerabdruck(path)


## Inhalt eines Spielstands; leer, wenn keiner existiert oder weder Datei
## noch Sicherung lesbar sind (Unterscheidung über lesen()).
static func load_data(path: String = SAVE_PATH) -> Dictionary:
	return lesen(path)["daten"]


## {"daten": Dictionary, "zustand": LEER|LESBAR|SICHERUNG|DEFEKT|ZU_NEU,
##  "sicherung_von": Zeitpunkt der geladenen Sicherung,
##  "grund": falsch geformtes Feld der Hauptdatei (form_fehler), sonst leer}
static func lesen(path: String = SAVE_PATH) -> Dictionary:
	var haupt: Variant = _lies_datei(path)
	var grund := ""
	if haupt != null:
		# Vor der Form: eine neuere Version darf Felder umgebaut haben. Auch
		# die Sicherung wird dann nicht geladen — der nächste Autosave
		# überschriebe sonst den neueren Stand mit dem älteren.
		if ist_zu_neu(haupt):
			_lesbar.erase(path)
			return {"daten": {}, "zustand": ZU_NEU, "sicherung_von": "", "grund": ""}
		grund = form_fehler(haupt)
		if grund.is_empty():
			_lesbar[path] = _fingerabdruck(path)
			return {"daten": haupt, "zustand": LESBAR, "sicherung_von": "", "grund": ""}
	_lesbar.erase(path)
	var bak_pfad := path + ".bak"
	if not has_save(path):
		# Abbruch zwischen den beiden Umbenennungen: die .tmp ist dann
		# vollständig (vorher geprüft) und neuer als die .bak.
		bak_pfad = path + ".tmp" if _lies_ladbar(path + ".tmp") != null else bak_pfad
	var bak: Variant = _lies_ladbar(bak_pfad)
	if bak != null:
		var zeit := String((bak as Dictionary).get("saved_at", ""))
		if zeit.is_empty():
			zeit = Time.get_datetime_string_from_unix_time(
				FileAccess.get_modified_time(bak_pfad), true)
		return {"daten": bak, "zustand": SICHERUNG, "sicherung_von": zeit, "grund": grund}
	if has_save(path) or FileAccess.file_exists(bak_pfad):
		return {"daten": {}, "zustand": DEFEKT, "sicherung_von": "", "grund": grund}
	return {"daten": {}, "zustand": LEER, "sicherung_von": "", "grund": ""}


## Stammt der Stand aus einer neueren Spielversion? (Ohne Versionsfeld: nein.)
static func ist_zu_neu(data: Dictionary) -> bool:
	var version: Variant = data.get("version")
	return _ist_zahl(version) and int(version) > VERSION


## Prüft die Typen der Hauptfelder gegen FELD_FORM. Leer = in Ordnung, sonst
## die erste Stelle, die nicht passt ("party", "party[2]", "chronik.bosse").
static func form_fehler(data: Dictionary) -> String:
	for feld in FELD_FORM:
		if not data.has(feld):
			continue
		var stelle := _form_stelle(feld, data[feld], FELD_FORM[feld])
		if not stelle.is_empty():
			return stelle
	return ""


static func _form_stelle(feld: String, wert: Variant, form: String) -> String:
	match form:
		ZAHL:
			return "" if _ist_zahl(wert) else feld
		TEXT:
			return "" if wert is String else feld
		LISTE:
			return "" if wert is Array else feld
		OBJEKT:
			return "" if wert is Dictionary else feld
		TEXTE, OBJEKTE:
			if not wert is Array:
				return feld
			for i in (wert as Array).size():
				var eintrag: Variant = wert[i]
				var passt: bool = eintrag is Dictionary if form == OBJEKTE \
					else (eintrag is String or eintrag is StringName)
				if not passt:
					return "%s[%d]" % [feld, i]
		ZAHLEN, LISTEN:
			if not wert is Dictionary:
				return feld
			for schluessel in (wert as Dictionary):
				var eintrag: Variant = wert[schluessel]
				var passt: bool = eintrag is Array if form == LISTEN else _ist_zahl(eintrag)
				if not passt:
					return "%s.%s" % [feld, schluessel]
	return ""


static func _ist_zahl(wert: Variant) -> bool:
	return typeof(wert) == TYPE_INT or typeof(wert) == TYPE_FLOAT


## Geparstes Dictionary, das dieses Spiel laden kann, sonst null (fehlt, kein
## JSON-Objekt, falsche Form, neuere Version).
static func _lies_ladbar(path: String) -> Variant:
	var data: Variant = _lies_datei(path)
	if data == null or ist_zu_neu(data) or not form_fehler(data).is_empty():
		return null
	return data


## Geparstes Dictionary oder null (fehlt, leer, kein gültiges JSON-Objekt).
static func _lies_datei(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text := file.get_as_text()
	file.close()
	# JSON-Instanz statt parse_string: ein kaputter Stand soll still als
	# unlesbar gelten, nicht als Engine-Fehler in der Konsole landen.
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return null
	return json.data


## Entfernt den Slot ganz: Hauptdatei, Sicherung und Reste. Die Kopie eines
## Stands aus einer älteren Speicherversion (.v2.sicherung) bleibt.
static func delete_save(path: String = SAVE_PATH) -> void:
	for pfad in [path, path + ".bak", path + ".tmp", path + ".defekt"]:
		if FileAccess.file_exists(pfad):
			DirAccess.remove_absolute(pfad)
	_lesbar.erase(path)
	_ohne_altstand.erase(path)
