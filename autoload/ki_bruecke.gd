extends Node
## Knoten /root/KiBruecke: lässt eine KI (Claude über einen Claude-Code-Mod)
## das Spiel ECHT spielen — sie liest den Spielzustand und gibt Befehle, die
## durch dieselben Wege laufen wie Tastatur und Maus (Kampfpläne, Knöpfe, Laufen).
##
## NUR AUS DEM QUELLTEXT: kein Autoload. GameState hängt das Skript nur im
## Editor-Build der Engine mit Startschalter `--ki` ein (hinter `--`, also
## `godot --path . -- --ki`). Die Release-EXE enthält dieses Skript nicht
## (exclude_filter im Export-Preset) und kann die Brücke nicht starten.
## Denkpause: steht der Held und läuft kein Autopilot, bewegen sich die Gegner
## nicht (`--ki-echtzeit` = Welt läuft weiter wie beim Menschen).
##
## Technik: winziger HTTP-Server NUR auf 127.0.0.1 (Port 7781, `--ki-port=N`).
##   GET  /zustand[?warten=1&seit=N]  » Spielzustand als JSON
##   POST /aktion[?warten=1]          » Befehl (JSON-Body), Antwort = Zustand
## `warten=1` hält die Antwort, bis das Spiel wieder auf eine Eingabe wartet
## (Kampfrunde fertig, Autopilot angekommen, Szene geladen) — höchstens
## WARTEN_MAX_MS. So muss der Mod nicht pollen.

const STANDARD_PORT := 7781
const WARTEN_MAX_MS := 25000
## Eine frisch geladene Szene gilt erst nach dieser Zeit als bedienbar.
const SZENE_RUHE_MS := 500
const LOG_MAX := 300
## Autopilot: aufgeben, wenn sich der Held so lange kaum bewegt.
const FEST_MS := 1500
const AUTOPILOT_MAX_MS := 60000
const TEXT_MAX := 12000
## Knopfliste begrenzen (Spieltest-Messung: 806 Einträge / 115 KB im vollen
## Inventar). Die Nummern bleiben durchgehend; der Rest steht am Ende als ein
## Eintrag mit nr 0. Kacheln einer Gruppe (Meta `ki_gruppe`, z. B. die
## Taschen) höchstens GRUPPE_MAX einzeln, der Rest zusammengefasst.
const KNOEPFE_MAX := 150
const GRUPPE_MAX := 60

var aktiv := false

var _server: TCPServer
var _verbindungen: Array[Dictionary] = []

var _log: Array[Dictionary] = []  ## {"nr": int, "text": String}
var _log_nr := 0

var _szene_id := 0
var _szene_seit_ms := 0

## Zuletzt gelistete Knöpfe (Nummer » Instanz-ID), für {"art": "knopf"}.
var _knoepfe: Array[int] = []

## Autopilot im Dungeon ({} = keiner): {"art", "id", "beschreibung", "szene",
## "start_ms", "pruef_pos", "pruef_ms", "jaeger", "dist", "dist_zelle"}.
var _ziel: Dictionary = {}
var _echtzeit := false
var _autopilot_ergebnis := ""
## taste "details": Tooltips mit im Bildschirmtext (und mehr Platz dafür).
var _details := false
const TEXT_MAX_DETAILS := 40000

## Ziele von {"art": "gehe"}: im Dungeon läuft der Autopilot hin, in der Stadt
## öffnet StadtSzene.ki_gehe_zu den Ort (portal = Dungeon-Tor).
const DUNGEON_ZIELE := ["gegner", "truhe", "ereignis", "portal", "treppe", "boss", "tresor", "erkunden"]
const STADT_ZIELE := ["portal", "taverne", "haendler", "schmiede", "lagerfeuer"]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # auch hinter pausierenden Hinweisen
	aktiv = _schalter_an()
	_echtzeit = _echtzeit_an()
	if not aktiv:
		set_process(false)
		return
	var port := _port()
	_server = TCPServer.new()
	if _server.listen(port, "127.0.0.1") != OK:
		push_error("KiBruecke: Port %d konnte nicht geöffnet werden." % port)
		aktiv = false
		set_process(false)
		return
	print("KiBruecke aktiv: http://127.0.0.1:%d" % port)
	melden(Loc.pick("KI-Brücke bereit.", "AI bridge ready."))


static func _schalter_an() -> bool:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	return OS.has_feature("editor") and "--ki" in args


static func _port() -> int:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if arg.begins_with("--ki-port="):
			return int(arg.get_slice("=", 1))
	return STANDARD_PORT


## Meldung fürs KI-Log (Kampflog, Dungeon-Meldungen). Ohne Schalter: nichts.
func melden(text: String) -> void:
	if not aktiv:
		return
	var sauber := _ohne_bbcode(text).strip_edges()
	if sauber.is_empty():
		return
	_log_nr += 1
	_log.append({"nr": _log_nr, "text": sauber})
	if _log.size() > LOG_MAX:
		_log.pop_front()


func _exit_tree() -> void:
	if _server != null:
		_server.stop()


# --- HTTP ----------------------------------------------------------------------

func _process(_delta: float) -> void:
	_szene_verfolgen()
	while _server.is_connection_available():
		var peer := _server.take_connection()
		_verbindungen.append({"peer": peer, "puffer": PackedByteArray(),
			"start": Time.get_ticks_msec(), "anfrage": {}})
	for verbindung in _verbindungen.duplicate():
		_bedienen(verbindung)


func _bedienen(verbindung: Dictionary) -> void:
	var peer: StreamPeerTCP = verbindung["peer"]
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		_verbindungen.erase(verbindung)
		return
	if verbindung["anfrage"].is_empty():
		var verfuegbar := peer.get_available_bytes()
		if verfuegbar > 0:
			var teil: Array = peer.get_partial_data(verfuegbar)
			if int(teil[0]) == OK:
				verbindung["puffer"].append_array(teil[1])
		var anfrage := _anfrage_lesen(verbindung["puffer"])
		if anfrage.is_empty():
			if Time.get_ticks_msec() - int(verbindung["start"]) > 5000:
				_antworten(verbindung, 408, {"fehler": "Zeitüberschreitung"})
			return
		verbindung["anfrage"] = anfrage
		_anfrage_ausfuehren(verbindung)
		return
	# Wartende Anfrage (warten=1): antworten, sobald das Spiel bereit ist.
	if _bereit() or Time.get_ticks_msec() > int(verbindung["warte_bis"]):
		_antworten(verbindung, 200, _antwort_mit_zustand(verbindung))


## Vollständige HTTP-Anfrage aus dem Puffer — {} solange noch Bytes fehlen.
func _anfrage_lesen(puffer: PackedByteArray) -> Dictionary:
	var text := puffer.get_string_from_utf8()
	var kopf_ende := text.find("\r\n\r\n")
	if kopf_ende < 0:
		return {}
	var zeilen := text.substr(0, kopf_ende).split("\r\n")
	var erste := zeilen[0].split(" ")
	if erste.size() < 2:
		return {"methode": "?", "pfad": "/", "query": {}, "body": ""}
	var laenge := 0
	for zeile in zeilen:
		if zeile.to_lower().begins_with("content-length:"):
			laenge = int(zeile.get_slice(":", 1).strip_edges())
	# Content-Length zählt Bytes, nicht Zeichen (Umlaute!).
	var body_start := text.substr(0, kopf_ende + 4).to_utf8_buffer().size()
	if puffer.size() - body_start < laenge:
		return {}
	var body := puffer.slice(body_start, body_start + laenge).get_string_from_utf8()
	var ziel := erste[1]
	var query := {}
	if "?" in ziel:
		for paar in ziel.get_slice("?", 1).split("&"):
			query[paar.get_slice("=", 0)] = paar.get_slice("=", 1).uri_decode() if "=" in paar else "1"
		ziel = ziel.get_slice("?", 0)
	return {"methode": erste[0], "pfad": ziel, "query": query, "body": body}


func _anfrage_ausfuehren(verbindung: Dictionary) -> void:
	var anfrage: Dictionary = verbindung["anfrage"]
	var query: Dictionary = anfrage["query"]
	verbindung["seit"] = int(query.get("seit", "0"))
	match [anfrage["methode"], anfrage["pfad"]]:
		["GET", "/zustand"]:
			pass
		["POST", "/aktion"]:
			var befehl: Variant = JSON.parse_string(anfrage["body"])
			if not (befehl is Dictionary):
				_antworten(verbindung, 400, {"fehler": "Body ist kein JSON-Objekt."})
				return
			verbindung["meldung"] = _aktion(befehl)
		_:
			_antworten(verbindung, 404, {"fehler": "Unbekannt: GET /zustand, POST /aktion"})
			return
	if query.get("warten", "0") == "1":
		# Erst ab dem nächsten Frame prüfen: ein Knopfdruck wechselt die
		# Szene oft verzögert, und „bereit“ hieße sonst noch die alte.
		verbindung["warte_bis"] = Time.get_ticks_msec() + WARTEN_MAX_MS
		_szene_seit_ms = Time.get_ticks_msec()
		return
	_antworten(verbindung, 200, _antwort_mit_zustand(verbindung))


func _antwort_mit_zustand(verbindung: Dictionary) -> Dictionary:
	var antwort := zustand(int(verbindung.get("seit", 0)))
	if verbindung.has("meldung"):
		antwort["meldung"] = verbindung["meldung"]
	return antwort


func _antworten(verbindung: Dictionary, code: int, daten: Dictionary) -> void:
	var peer: StreamPeerTCP = verbindung["peer"]
	var body := JSON.stringify(daten).to_utf8_buffer()
	var kopf := "HTTP/1.1 %d %s\r\nContent-Type: application/json; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" \
		% [code, "OK" if code == 200 else "Fehler", body.size()]
	peer.put_data(kopf.to_utf8_buffer())
	peer.put_data(body)
	peer.disconnect_from_host()
	_verbindungen.erase(verbindung)


# --- Szene & Bereitschaft ---------------------------------------------------------

func _szene_verfolgen() -> void:
	var szene := get_tree().current_scene
	var id := szene.get_instance_id() if szene != null else 0
	if id != _szene_id:
		_szene_id = id
		_szene_seit_ms = Time.get_ticks_msec()
		_knoepfe.clear()
		if not _ziel.is_empty():
			_ziel_ende(Loc.pick("Szene gewechselt.", "Scene changed."))


func _szenen_art(szene: Node) -> String:
	if szene == null:
		return "laedt"
	if szene.has_method("_set_plan") and szene.get("battle") != null:
		return "kampf"
	if szene.has_method("_ki_autopilot") and szene.get("map") != null:
		return "dungeon"
	return "menue"


## Wartet das Spiel gerade auf eine Eingabe?
func _bereit() -> bool:
	var szene: Variant = get_tree().current_scene
	if szene == null or Time.get_ticks_msec() - _szene_seit_ms < SZENE_RUHE_MS:
		return false
	var fenster := _fenster_vorn(szene)
	if fenster != null:
		# Solange das Fenster seine Eingabe sperrt, täte ein Druck dort nichts.
		if fenster is BossWahlFenster:
			return (fenster as BossWahlFenster).bereit()
		return HaendlerFenster.bereit(fenster)
	match _szenen_art(szene):
		"kampf":
			var kampf: Variant = szene
			if kampf.battle.is_over:
				return not _sichtbare_knoepfe(szene).is_empty()
			return _kampf_wartet_auf_befehl(kampf)
		"dungeon":
			if szene.get("_abschluss") != null:
				return true  # Abschlussfenster wartet auf den Knopf
			return _ziel.is_empty() and not szene.get("_entering_battle")
	return true


## Offenes Fenster, das alles dahinter verdeckt: die Wahl nach einem ersten Boss-Sieg
## (Dungeon und Stadt) oder der fahrende Händler. null = keins von beiden.
func _fenster_vorn(szene: Variant) -> CanvasLayer:
	if szene == null:
		return null
	var wahl := BossWahlFenster.offenes(szene)
	if wahl != null:
		return wahl
	var haendler: Variant = szene.get("_haendler_fenster")
	return haendler if is_instance_valid(haendler) and HaendlerFenster.ist_offen(haendler) else null


func _kampf_wartet_auf_befehl(kampf: Variant) -> bool:
	# Während des Auftritts eines großen Bosses gibt es noch kein Befehlsmenü.
	return kampf._active != null and not kampf._resolving and not kampf._auftritt_laeuft \
		and kampf._active in kampf._pending_local


# --- Zustand ---------------------------------------------------------------------

func zustand(seit_log := 0) -> Dictionary:
	var szene: Variant = get_tree().current_scene
	var art := _szenen_art(szene)
	var daten := {
		"szene": art,
		"szene_datei": szene.scene_file_path if szene != null else "",
		"bereit": _bereit(),
		"log": _log_seit(seit_log),
		"log_nr": _log_nr,
	}
	var gs: Variant = _gs()
	if gs != null:
		daten["gold"] = gs.gold
		daten["party"] = _party_daten(gs.party)
	match art:
		"kampf":
			daten["kampf"] = _kampf_daten(szene)
		"dungeon":
			daten["dungeon"] = _dungeon_daten(szene)
	if not _autopilot_ergebnis.is_empty():
		daten["autopilot"] = _autopilot_ergebnis
	# Knöpfe überall (Menüs, Hub, Kampfende, Hinweise); Texte nur, wo es
	# keinen eigenen Zustand gibt bzw. nach dem Kampf (Beute, Level-ups).
	daten["knoepfe"] = _knoepfe_listen(szene)
	if art == "menue" or art == "laedt" or (art == "kampf" and szene.battle.is_over) or _fenster_vorn(szene) != null:
		daten["texte"] = _texte(szene)
	elif art == "dungeon" and szene.get("_abschluss") != null:
		var abschluss_texte: Array[String] = []
		_texte_sammeln(szene.get("_abschluss"), abschluss_texte)
		daten["texte"] = _gekuerzt("\n".join(abschluss_texte), TEXT_MAX)
	elif art == "dungeon" and szene.has_method("portal_offen") and szene.portal_offen() \
			and szene.get("_portal_fenster") is Node:
		# Rückfrage „Portal betreten?“: Stufe, Biom, Affixe und Regeln der Portal-Karte.
		var portal_texte: Array[String] = []
		_texte_sammeln(szene.get("_portal_fenster"), portal_texte)
		daten["texte"] = _gekuerzt("\n".join(portal_texte), TEXT_MAX)
	return daten


func _log_seit(nr: int) -> Array:
	var out: Array = []
	for eintrag in _log:
		if int(eintrag["nr"]) > nr:
			out.append(eintrag["text"])
	return out


func _party_daten(party: Array) -> Array:
	var out: Array = []
	for held: Combatant in party:
		out.append({"name": held.display_name, "lv": held.level,
			"hp": "%d/%d" % [held.hp, held.max_hp], "mp": "%d/%d" % [held.mp, held.max_mp],
			"punkte": held.stat_points, "status": _status_namen(held)})
	return out


func _status_namen(kaempfer: Combatant) -> Array:
	var out: Array = []
	for eintrag in kaempfer.statuses:
		out.append(Battle.status_label(eintrag, kaempfer))
	return out


func _kampf_daten(kampf: Variant) -> Dictionary:
	var battle: Battle = kampf.battle
	var daten := {"runde": battle.round_number + 1, "boss": battle.has_boss(),
		"vorbei": battle.is_over}
	for feind in battle.enemies:
		if feind.grosser_boss != &"":
			# Was das Banner und der Tooltip im Spiel zeigen.
			daten["grosser_boss"] = {"name": GrosseBosse.anzeige_name(feind.grosser_boss),
				"titel": GrosseBosse.titel(feind.grosser_boss), "regel": GrosseBosse.regel_text(feind.grosser_boss)}
			break
	var helden: Array = []
	for held in battle.players:
		var held_daten := {"id": int(kampf._net_ids.get(held, -1)), "name": held.display_name,
			"lv": held.level, "hp": "%d/%d" % [held.hp, held.max_hp],
			"mp": "%d/%d" % [held.mp, held.max_mp], "lebt": held.is_alive(),
			"status": _status_namen(held), "plan": kampf._plan_text(held),
			"beschworen": held.is_summon}
		_regel_eintragen(held_daten, kampf, held)
		helden.append(held_daten)
	daten["helden"] = helden
	var gegner: Array = []
	for feind in battle.enemies:
		# Gefallene nur, wenn sie wieder aufstehen (Zwillinge): kein Ziel, aber
		# im Spiel steht es an ihrem Feld.
		if not feind.is_alive() and (kampf._regel_jetzt(feind) as Dictionary).is_empty():
			continue
		var elemente: Array = []
		for paar in KampfUi.element_wissen(feind):
			elemente.append("%s x%.2f" % [Enums.Element.keys()[int(paar[0])], float(paar[1])])
		# HP als Prozent: so viel verrät auch die Lebensleiste im Spiel.
		var feind_daten := {"id": int(kampf._net_ids.get(feind, -1)), "name": feind.display_name,
			"lv": feind.level, "lebt": feind.is_alive(),
			"hp_prozent": maxi(1, ceili(100.0 * feind.hp / maxf(1.0, feind.max_hp))) if feind.is_alive() else 0,
			"status": _status_namen(feind), "bekannte_elemente": elemente, "boss": feind.is_boss,
			"laedt_auf": feind.charge_active}
		if feind.stand_max > 0:
			feind_daten["standfestigkeit"] = "%d/%d" % [kampf._stand_jetzt(feind), feind.stand_max]
			feind_daten["taumelt"] = kampf._taumelt_jetzt(feind)
		_regel_eintragen(feind_daten, kampf, feind)
		gegner.append(feind_daten)
	daten["gegner"] = gegner
	var reihe: Array = []
	for kaempfer: Combatant in kampf.zugfolge():
		reihe.append(kaempfer.display_name)
	daten["zugfolge"] = reihe
	if _kampf_wartet_auf_befehl(kampf):
		var held: Combatant = kampf._active
		var skills: Array = []
		for i in mini(held.skills.size(), held.skill_slots()):
			var skill: Skill = held.skills[i]
			if skill.get_sources().is_empty():
				continue
			skills.append({"nr": i, "name": skill.display_name, "mp": skill.get_mp_cost(held),
				"form": Enums.SkillForm.keys()[skill.get_form()], "nutzbar": skill.is_valid(held) and skill.usable_with_weapon(held)})
		# Items: nur das Inventar des Helden, der dran ist.
		var items: Array = []
		for gruppe in held.items_gruppiert():
			var def: ConsumableDef = gruppe[0]
			items.append({"id": String(def.id), "name": def.display_name, "anzahl": int(gruppe[1])})
		daten["befehl_fuer"] = {"name": held.display_name, "skills": skills, "items": items,
			"waffenset_wechsel": held.has_second_weapon_set(),
			"fliehen": not battle.has_boss() and not (kampf.has_method("befehl_gesperrt")
				and not String(kampf.befehl_gesperrt("flee")).is_empty()),
			"zuruecknehmen": not kampf._local_done.is_empty()}
	return daten


## Zustand der Boss-Regel an diesem Kämpfer, im Wortlaut der Anzeige („Hitze
## 9/20“). Ohne Zustand fehlt das Feld.
func _regel_eintragen(daten: Dictionary, kampf: Variant, kaempfer: Combatant) -> void:
	var text := GrosseBosse.anzeige_text(kampf._regel_jetzt(kaempfer))
	if not text.is_empty():
		daten["regel"] = text


## Zustand im Dungeon. `ort` ist "haupt" oder "portal", `ebene` zählt am
## jeweiligen Ort ab 1 („Boss“ auf Boss-Ebenen), `karte` ist der Name des
## Abschnitts bzw. der Portal-Karte. `ruecksprung_ebene` (nur im Portal) ist die
## Haupt-Ebene, auf die Boss-Sieg und Esc zurückführen. `portal_weg` ist die
## Weglänge zum erkundeten Portal, sonst -1.
func _dungeon_daten(dungeon: Variant) -> Dictionary:
	var map: DungeonMap = dungeon.map
	var card: DungeonCard = dungeon.card
	var spieler: Vector2i = dungeon._pos_to_cell(dungeon.player_pos)
	var weg := map.distances_from(spieler)
	var erkundet: Dictionary = dungeon._explored_cells
	var sichtbar: Dictionary = dungeon._visible_cells
	var im_portal := card != null and card.portal_ebenen > 0
	var daten := {
		"karte": card.display_name if card != null else "",
		"stufe": DungeonGenerator.gegner_stufe(card, int(dungeon.floor_index)) if card != null else 0,
		"ort": "portal" if im_portal else "haupt",
		"ebene": "Boss" if map.has_boss else str(dungeon.floor_index + 1),
		"sonderregel": Sonderregeln.name_von(card),
		"spieler_zelle": [spieler.x, spieler.y],
		"portal_weg": -1,
	}
	var gs: Variant = _gs()
	if im_portal and gs != null:
		daten["ruecksprung_ebene"] = gs.haupt_ebene() + 1
	var gegner: Array = []
	for feind: Dictionary in dungeon._enemies:
		var zelle: Vector2i = dungeon._pos_to_cell(feind["pos"])
		if not sichtbar.has(zelle):
			continue
		var archetyp: EnemyArchetype = feind.get("archetype")
		var eintrag := {"id": int(feind["id"]), "name": archetyp.display_name if archetyp != null else "?",
			"weg": int(weg.get(zelle, -1)), "jagt_dich": bool(feind.get("jagd", false))}
		# Im Spiel sichtbar (Schlüssel-Symbol am Gegner) — also auch der KI melden.
		if feind.get("schluessel", false):
			eintrag["traegt_schluessel"] = true
		gegner.append(eintrag)
	daten["gegner_in_sicht"] = gegner
	var truhen: Array = []
	for truhe: Dictionary in dungeon._chests:
		var zelle: Vector2i = dungeon._pos_to_cell(truhe["pos"])
		if erkundet.has(zelle):
			truhen.append({"id": int(truhe["id"]), "weg": int(weg.get(zelle, -1))})
	daten["truhen"] = truhen
	var ereignisse: Array = []
	for ereignis: Dictionary in dungeon._events:
		var zelle: Vector2i = dungeon._pos_to_cell(ereignis["pos"])
		if erkundet.has(zelle):
			ereignisse.append({"id": int(ereignis["id"]),
				"typ": DungeonGenerator.EventType.keys()[int(ereignis["type"])],
				"weg": int(weg.get(zelle, -1))})
	daten["ereignisse"] = ereignisse
	var portal := _portal_zelle(dungeon)
	if portal.x >= 0:
		daten["portal_weg"] = int(weg.get(portal, -1))
	if map.stairs_cell.x >= 0 and erkundet.has(map.stairs_cell):
		daten["treppe_weg"] = int(weg.get(map.stairs_cell, -1))
	if dungeon._boss_alive and erkundet.has(map.boss_cell):
		daten["boss_weg"] = int(weg.get(map.boss_cell, -1))
	if not dungeon._tresor.is_empty():
		var tresor_zelle: Vector2i = dungeon._pos_to_cell(dungeon._tresor["pos"])
		if erkundet.has(tresor_zelle):
			daten["tresor"] = {"weg": int(weg.get(tresor_zelle, -1)), "schluessel": dungeon.hat_schluessel()}
	var offen := 0
	for zelle in weg:
		if not erkundet.has(zelle):
			offen += 1
	daten["unerkundete_erreichbare_felder"] = offen
	# Opferstein/Schrein/Portal direkt vor dem Helden: taste "interagieren" benutzt ihn.
	var nah: Dictionary = dungeon._ereignis_nah
	if not nah.is_empty():
		daten["ereignis_nah"] = {"id": int(nah["id"]),
			"typ": DungeonGenerator.EventType.keys()[int(nah["type"])],
			"text": _ohne_bbcode(dungeon.ereignis_text(nah))}
	if not _ziel.is_empty():
		daten["unterwegs_zu"] = _ziel["beschreibung"]
	return daten


# --- Knöpfe & Texte (allgemeine Bedienung) -------------------------------------------

func _knoepfe_listen(szene: Node) -> Array:
	_knoepfe.clear()
	var out: Array = []
	var gruppen := {}  ## Gruppe » gemeldete Anzahl
	var gruppen_rest := {}  ## Gruppe » nicht einzeln gemeldet
	var rest := 0
	for element in _sichtbare_knoepfe(szene):
		var gruppe := String(element.get_meta(&"ki_gruppe", ""))
		if not gruppe.is_empty():
			if int(gruppen.get(gruppe, 0)) >= GRUPPE_MAX:
				gruppen_rest[gruppe] = int(gruppen_rest.get(gruppe, 0)) + 1
				continue
		if _knoepfe.size() >= KNOEPFE_MAX:
			rest += 1
			continue
		if not gruppe.is_empty():
			gruppen[gruppe] = int(gruppen.get(gruppe, 0)) + 1
		_knoepfe.append(element.get_instance_id())
		if not element is Button:
			out.append({"nr": _knoepfe.size(), "text": _ki_text(element)})
			continue
		var knopf := element as Button
		var text := knopf.text.strip_edges().replace("\n", " · ")
		if text.is_empty():
			text = knopf.tooltip_text.left(40)
		var auswahl := _auswahl_eintraege(knopf)
		if not auswahl.is_empty():
			# Auswahllisten öffnen ein Popup, das die Brücke nicht sieht —
			# darum die Einträge gleich mitliefern (wählen: knopf nr + id).
			var teile: Array[String] = []
			for i in auswahl.size():
				teile.append("%d %s" % [i + 1, auswahl[i]])
			text += Loc.pick("%s (Auswahl id: %s)", "%s (choice id: %s)") % ["" if text.ends_with("▾") else " ▾", " · ".join(teile)]
		out.append({"nr": _knoepfe.size(), "text": text})
	for gruppe in gruppen_rest:
		out.append({"nr": 0, "text": Loc.pick("+%d weitere Kacheln (%s) — Filter oder Seite wechseln", "+%d more tiles (%s) — change filter or page") % [
			gruppen_rest[gruppe], gruppe]})
	if rest > 0:
		out.append({"nr": 0, "text": Loc.pick("+%d weitere Knöpfe (nicht nummeriert)", "+%d more buttons (not numbered)") % rest})
	return out


## Einträge einer Auswahlliste (OptionButton) oder eines Menüknopfs
## (MenuButton), ohne Trenner — sonst leer.
func _auswahl_eintraege(knopf: Button) -> Array[String]:
	var out: Array[String] = []
	var popup: PopupMenu = null
	if knopf is OptionButton:
		popup = (knopf as OptionButton).get_popup()
	elif knopf is MenuButton:
		popup = (knopf as MenuButton).get_popup()
	if popup == null:
		return out
	for i in popup.item_count:
		if not popup.is_item_separator(i):
			out.append(popup.get_item_text(i).strip_edges())
	return out


## Wählt Eintrag `wahl` (1-basiert, ohne Trenner) wie ein Klick im Popup.
func _auswahl_waehlen(knopf: Button, wahl: int) -> String:
	var eintraege := _auswahl_eintraege(knopf)
	if wahl < 1 or wahl > eintraege.size():
		var teile: Array[String] = []
		for i in eintraege.size():
			teile.append("%d %s" % [i + 1, eintraege[i]])
		return Loc.pick("Fehler: Auswahlliste — id angeben (%s).", "Error: choice list — give an id (%s).") % " · ".join(teile)
	var popup: PopupMenu = (knopf as OptionButton).get_popup() if knopf is OptionButton \
		else (knopf as MenuButton).get_popup()
	var index := -1
	var gezaehlt := 0
	for i in popup.item_count:
		if popup.is_item_separator(i):
			continue
		gezaehlt += 1
		if gezaehlt == wahl:
			index = i
			break
	if popup.is_item_disabled(index):
		return Loc.pick("Fehler: Eintrag „%s“ ist gesperrt.", "Error: entry \"%s\" is locked.") % eintraege[wahl - 1]
	if knopf is OptionButton:
		var option := knopf as OptionButton
		option.select(index)
		option.item_selected.emit(index)
	else:
		popup.id_pressed.emit(popup.get_item_id(index))
		popup.index_pressed.emit(index)
	melden(Loc.pick("KI wählt: %s", "AI picks: %s") % eintraege[wahl - 1])
	return "ok: %s" % eintraege[wahl - 1]


## Was Knopfliste und Bildschirmtext lesen: Szene und Overlays. Vor einem Fenster, das
## alles verdeckt (_fenster_vorn), nur dieses und was noch darüber liegt (Netz-Fragen).
func _sichtbare_wurzeln(szene: Node) -> Array[Node]:
	var out: Array[Node] = []
	var fenster := _fenster_vorn(szene)
	if fenster != null:
		out.append(fenster)
	for kind in get_tree().root.get_children():
		if kind == self:
			continue
		if fenster == null:
			out.append(kind)
		else:
			_ebenen_darueber(kind, fenster, out)
	return out


func _ebenen_darueber(knoten: Node, fenster: CanvasLayer, out: Array[Node]) -> void:
	if knoten == fenster:
		return
	if knoten is CanvasLayer and (knoten as CanvasLayer).layer > fenster.layer:
		out.append(knoten)
		return
	for kind in knoten.get_children():
		_ebenen_darueber(kind, fenster, out)


## Sichtbare, nutzbare Knöpfe der Szene UND der Overlays (Hinweise, Koop) —
## dazu Kacheln/Klötze, die sich mit Meta `ki_klick` (Callable) und `ki_text`
## (String oder Callable → String, "" = gerade nicht nutzbar) als Knopf melden.
func _sichtbare_knoepfe(szene: Node) -> Array[Control]:
	var out: Array[Control] = []
	for wurzel in _sichtbare_wurzeln(szene):
		_knoepfe_sammeln(wurzel, out)
	return out


func _knoepfe_sammeln(knoten: Node, out: Array[Control]) -> void:
	if knoten is CanvasItem and not (knoten as CanvasItem).is_visible_in_tree():
		return
	if knoten is CanvasLayer and not (knoten as CanvasLayer).visible:
		return
	if knoten is Button and not (knoten as Button).disabled:
		var knopf := knoten as Button
		if not knopf.text.strip_edges().is_empty() or not knopf.tooltip_text.is_empty():
			out.append(knopf)
	elif knoten is Control and knoten.has_meta(&"ki_klick") and not _ki_text(knoten).is_empty():
		out.append(knoten)
	for kind in knoten.get_children():
		_knoepfe_sammeln(kind, out)


func _ki_text(element: Node) -> String:
	var text: Variant = element.get_meta(&"ki_text", "")
	if text is Callable:
		text = (text as Callable).call()
	return String(text).strip_edges().replace("\n", " · ")


func _texte(szene: Node) -> String:
	var teile: Array[String] = []
	# Nach dem Kampf zählt nur das Ergebnis-Fenster (Beute, Level-ups) — das
	# zuletzt eingehängte CenterContainer; das Kampflog steht schon im Log.
	if _szenen_art(szene) == "kampf":
		for i in range(szene.get_child_count() - 1, -1, -1):
			if szene.get_child(i) is CenterContainer:
				_texte_sammeln(szene.get_child(i), teile)
				return _gekuerzt("\n".join(teile), TEXT_MAX)
	for wurzel in _sichtbare_wurzeln(szene):
		_texte_sammeln(wurzel, teile)
	return _gekuerzt("\n".join(teile), TEXT_MAX_DETAILS if _details else TEXT_MAX)


## Text auf höchstens `max_zeichen` kürzen; gekürzt endet er mit einem Hinweis
## (Spieltest 11: ein langer Bildschirmtext brach mitten im Satz ab).
static func _gekuerzt(text: String, max_zeichen: int) -> String:
	if text.length() <= max_zeichen:
		return text
	return text.left(max_zeichen) + Loc.pick("\n… (gekürzt, %d Zeichen weggelassen)",
		"\n… (cut, %d characters left out)") % (text.length() - max_zeichen)


func _texte_sammeln(knoten: Node, teile: Array[String]) -> void:
	if knoten is CanvasItem and not (knoten as CanvasItem).is_visible_in_tree():
		return
	if knoten.has_meta(UiTheme.FOKUS_TAFEL):
		return  # Tastatur-Tafel: ihr Text ist der Tooltip des Elements (siehe „details“)
	if _details and knoten is Control and not (knoten as Control).tooltip_text.strip_edges().is_empty():
		var tipp := "ⓘ " + (knoten as Control).tooltip_text.strip_edges().replace("\n", " · ")
		if teile.is_empty() or teile.back() != tipp:
			teile.append(tipp)
	if knoten is Button:
		# Nutzbare Knöpfe stehen schon in der Knopf-Liste. Gesperrte fehlen
		# dort — hier mit Marke: ▶ = gerade gewählt (UiTheme.als_aktiv), ✕ = gesperrt.
		var knopf := knoten as Button
		var beschriftung := knopf.text.strip_edges().replace("\n", " · ")
		if knopf.disabled and not beschriftung.is_empty():
			var aktiv := knopf.has_theme_color_override("font_disabled_color")
			# Steht die Marke schon im Knopftext (z. B. „✕ Meisterschaft“), nicht doppeln.
			teile.append(("▶ " if aktiv else "" if beschriftung.begins_with("✕") else "✕ ") + beschriftung)
		return
	var text := ""
	if knoten is Label:
		text = (knoten as Label).text
	elif knoten is RichTextLabel:
		text = (knoten as RichTextLabel).get_parsed_text()
	text = text.strip_edges()
	# Nur direkt aufeinanderfolgende Doppel weglassen — gleiche Texte an
	# verschiedenen Stellen (z. B. zwei Gegenstände mit gleicher Vorschau) bleiben.
	if not text.is_empty() and (teile.is_empty() or teile.back() != text):
		teile.append(text)
	for kind in knoten.get_children():
		_texte_sammeln(kind, teile)


# --- Aktionen --------------------------------------------------------------------

## Führt einen Befehl aus und gibt eine kurze Rückmeldung (Fehler beginnen mit „Fehler:“).
func _aktion(befehl: Dictionary) -> String:
	var szene: Variant = get_tree().current_scene
	_autopilot_ergebnis = ""
	match String(befehl.get("art", "")):
		"knopf":
			return _knopf_druecken(int(befehl.get("nr", 0)), int(befehl.get("id", 0)))
		"kampf":
			if _szenen_art(szene) != "kampf":
				return Loc.pick("Fehler: kein Kampf.", "Error: not in a battle.")
			return _kampf_befehl(szene, befehl)
		"gehe":
			if _szenen_art(szene) == "dungeon":
				return _ziel_setzen(szene, befehl)
			if szene != null and szene.has_method("ki_gehe_zu"):
				return _stadt_ziel(szene, String(befehl.get("ziel", "")))
			return Loc.pick("Fehler: weder im Dungeon noch in der Stadt.", "Error: neither in the dungeon nor in town.")
		"stopp":
			_ziel_ende(Loc.pick("Angehalten.", "Stopped."))
			return "ok"
		"taste":
			return _taste(String(befehl.get("taste", "")))
		"punkte":
			return _punkte_verteilen(befehl)
	return Loc.pick("Fehler: unbekannte art. Erlaubt: knopf, kampf, gehe, stopp, taste, punkte.",
		"Error: unknown art. Allowed: knopf, kampf, gehe, stopp, taste, punkte.")


func _knopf_druecken(nr: int, wahl := 0) -> String:
	if nr < 1 or nr > _knoepfe.size():
		return Loc.pick("Fehler: Knopf %d gibt es nicht (erst Zustand holen).", "Error: button %d does not exist (get the state first).") % nr
	var element := instance_from_id(_knoepfe[nr - 1]) as Control
	if element != null and not element is Button and element.has_meta(&"ki_klick"):
		var name := _ki_text(element)
		if not element.is_visible_in_tree() or name.is_empty():
			return Loc.pick("Fehler: Knopf %d ist nicht mehr da.", "Error: button %d is gone.") % nr
		(element.get_meta(&"ki_klick") as Callable).call()
		melden(Loc.pick("KI klickt: %s", "AI clicks: %s") % name.left(60))
		return "ok: %s" % name
	var knopf := element as Button
	if knopf == null or not knopf.is_visible_in_tree() or knopf.disabled:
		return Loc.pick("Fehler: Knopf %d ist nicht mehr da.", "Error: button %d is gone.") % nr
	if knopf is OptionButton or knopf is MenuButton:
		return _auswahl_waehlen(knopf, wahl)
	var text := knopf.text.replace("\n", " · ")
	knopf.pressed.emit()
	melden(Loc.pick("KI drückt: %s", "AI presses: %s") % text)
	return "ok: %s" % text


func _kampf_befehl(kampf: Variant, befehl: Dictionary) -> String:
	if kampf.battle.is_over:
		return Loc.pick("Fehler: Der Kampf ist vorbei — Knöpfe benutzen.", "Error: the battle is over — use the buttons.")
	var wahl := String(befehl.get("befehl", ""))
	if wahl == "zuruecknehmen":
		if kampf._local_done.is_empty():
			return Loc.pick("Fehler: nichts zurückzunehmen.", "Error: nothing to take back.")
		kampf._undo_last_plan()
		return "ok"
	if not _kampf_wartet_auf_befehl(kampf):
		return Loc.pick("Fehler: Die Runde läuft gerade — warten.", "Error: the round is running — wait.")
	var held: Combatant = kampf._active
	if wahl == "waffenwechsel":
		if not held.has_second_weapon_set():
			return Loc.pick("Fehler: %s hat kein zweites Waffenset.", "Error: %s has no second weapon set.") % held.display_name
		held.swap_weapon_set()
		kampf._on_log(Loc.pick("%s wechselt das Waffenset.", "%s swaps weapon sets.") % held.display_name)
		kampf._refresh_all()
		kampf._show_actions(held)
		return Loc.pick("ok (freie Aktion, %s ist weiter dran)", "ok (free action, %s is still up)") % held.display_name
	var art: String = {"angriff": "attack", "skill": "skill", "item": "item", "verteidigen": "defend",
		"konzentrieren": "focus", "fliehen": "flee"}.get(wahl, "")
	if art.is_empty():
		return Loc.pick("Fehler: befehl muss angriff, skill, item, verteidigen, konzentrieren, fliehen, waffenwechsel oder zuruecknehmen sein.",
			"Error: befehl must be angriff, skill, item, verteidigen, konzentrieren, fliehen, waffenwechsel or zuruecknehmen.")
	if art == "flee" and kampf.battle.has_boss():
		return Loc.pick("Fehler: Vor Bossen gibt es keine Flucht.", "Error: there is no fleeing from bosses.")
	if kampf.has_method("befehl_gesperrt") and not String(kampf.befehl_gesperrt(art)).is_empty():
		return Loc.pick("Fehler: ", "Error: ") + String(kampf.befehl_gesperrt(art))
	# Dieselbe Übersetzung wie für Koop-Mitspieler: geprüft, Ungültiges fällt auf.
	var daten := {"kind": art, "target": int(befehl.get("ziel", -1)),
		"skill": int(befehl.get("skill", -1)), "item": String(befehl.get("item", ""))}
	if art == "skill" and int(daten["skill"]) >= 0 and int(daten["skill"]) < held.skills.size():
		var gewaehlt: Skill = held.skills[int(daten["skill"])]
		if not gewaehlt.usable_with_weapon(held):
			return Loc.pick("Fehler: %s braucht %s.", "Error: %s needs %s.") % [gewaehlt.display_name,
				BlockLibrary.families_label(gewaehlt.required_weapon_families())]
	var plan: Dictionary = kampf._plan_from_net(held, daten)
	if plan.has("fehler"):
		return Loc.pick("Fehler: ", "Error: ") + String(plan["fehler"])
	if String(plan["kind"]) != art:
		return Loc.pick("Fehler: ungültig (Skill-Nummer, MP, Item oder Ziel prüfen).", "Error: invalid (check skill number, MP, item or target).")
	if art == "item" and held.item_anzahl(StringName(daten["item"])) <= 0:
		return Loc.pick("Fehler: Item %s ist nicht mehr da.", "Error: item %s is gone.") % daten["item"]
	kampf._set_plan(held, plan)
	return "ok: %s » %s" % [held.display_name, kampf._describe_plan(plan)]


func _punkte_verteilen(befehl: Dictionary) -> String:
	var name := String(befehl.get("held", ""))
	var stat := StringName(String(befehl.get("stat", "")))
	var anzahl := maxi(1, int(befehl.get("anzahl", 1)))
	for held: Combatant in _gs().party:
		if held.display_name != name:
			continue
		var verteilt := 0
		for i in anzahl:
			if held.spend_stat_point(stat):
				verteilt += 1
		if verteilt == 0:
			return Loc.pick("Fehler: keine Punkte frei oder unbekannter Wert. Werte: %s", "Error: no free points or unknown stat. Stats: %s") % ", ".join(StatBlock.STAT_NAMES)
		melden("%s: +%d %s" % [name, verteilt, stat])
		# Offene „Punkte verteilen“-Knöpfe im Kampfende nachziehen.
		for knopf in get_tree().get_nodes_in_group(&"punkte_knopf"):
			if knopf is Button and knopf.get_meta(&"held", null) == held:
				(knopf as Button).text = KampfUi.punkte_text(held)
				(knopf as Button).disabled = held.stat_points <= 0
		# Statuspunkte-Seite (Inventar) neu aufbauen, sonst zeigt sie alte Werte.
		var szene: Variant = get_tree().current_scene
		if szene != null and szene.scene_file_path.ends_with("inventory_scene.tscn") and szene.has_method("_refresh"):
			szene._refresh()
		return Loc.pick("ok: %d Punkt(e) in %s, noch %d frei", "ok: %d point(s) into %s, %d left") % [verteilt, stat, held.stat_points]
	return Loc.pick("Fehler: Held %s nicht in der Party.", "Error: hero %s is not in the party.") % name


## Stadt: Held an die Tür stellen und den Ort öffnen. Der Einstieg in den
## Dungeon läuft danach über die Knöpfe des Einstiegsfensters.
func _stadt_ziel(stadt: Variant, ziel: String) -> String:
	if ziel not in STADT_ZIELE:
		return Loc.pick("Fehler: ziel muss in der Stadt %s sein.", "Error: in town, ziel must be one of %s.") % ", ".join(STADT_ZIELE)
	if not stadt.ki_gehe_zu(StringName(ziel)):
		return Loc.pick("Fehler: %s lässt sich gerade nicht öffnen (offenes Fenster zuerst schließen).",
			"Error: %s cannot be opened right now (close the open window first).") % ziel
	melden(Loc.pick("KI geht zu: %s", "AI goes to: %s") % ziel)
	return "ok: %s" % ziel


## Tasten wie ein Spieler sie drückt (Dungeon: Esc verlassen, E Opferstein, …).
func _taste(name: String) -> String:
	var ereignis: InputEvent
	match name:
		"details":
			# Tooltips (Klotz-Beschreibungen, Trainings-Schwellen, Item-Werte)
			# mit in den Bildschirmtext — sonst sieht die KI sie nie.
			_details = not _details
			return Loc.pick("ok: Details %s", "ok: details %s") % (Loc.pick("an (Tooltips im Bildschirmtext)", "on (tooltips in the screen text)") if _details else Loc.pick("aus", "off"))
		"esc":
			var taste := InputEventKey.new()
			taste.keycode = KEY_ESCAPE
			taste.pressed = true
			ereignis = taste
		"interagieren", "inventar", "werkstatt":
			# Die echte belegte Taste schicken: der Dungeon nimmt nur
			# InputEventKey an (Spieltest 2026-10-22: Opferstein ging nicht).
			var aktion: StringName = {"interagieren": &"interact", "inventar": &"open_inventory",
				"werkstatt": &"open_workshop"}[name]
			for belegt in InputMap.action_get_events(aktion):
				if belegt is InputEventKey:
					var taste := (belegt as InputEventKey).duplicate() as InputEventKey
					taste.pressed = true
					ereignis = taste
					break
			if ereignis == null:
				return Loc.pick("Fehler: keine Taste für %s belegt.", "Error: no key bound for %s.") % name
		_:
			return Loc.pick("Fehler: taste muss esc, interagieren, inventar, werkstatt oder details sein.",
				"Error: taste must be esc, interagieren, inventar, werkstatt or details.")
	Input.parse_input_event(ereignis)
	# Auch loslassen, sonst gilt die Taste für Godot als dauerhaft gehalten.
	var los := ereignis.duplicate() as InputEvent
	los.set("pressed", false)
	Input.parse_input_event(los)
	return "ok"


# --- Autopilot (Dungeon-Zielbefehle) -------------------------------------------------

func _ziel_setzen(dungeon: Variant, befehl: Dictionary) -> String:
	var art := String(befehl.get("ziel", ""))
	var id := int(befehl.get("id", -1))
	if art not in DUNGEON_ZIELE:
		return Loc.pick("Fehler: ziel muss im Dungeon %s sein.", "Error: in the dungeon, ziel must be one of %s.") % ", ".join(DUNGEON_ZIELE)
	var jaeger: Array = []
	for feind: Dictionary in dungeon._enemies:
		if feind.get("jagd", false):
			jaeger.append(int(feind["id"]))
	_ziel = {"art": art, "id": id, "szene": dungeon.get_instance_id(),
		"start_ms": Time.get_ticks_msec(), "pruef_pos": dungeon.player_pos,
		"pruef_ms": Time.get_ticks_msec(), "jaeger": jaeger,
		"beschreibung": art + ("" if id < 0 else " %d" % id)}
	var zelle := _ziel_zelle(dungeon)
	# Fair bleiben: nur ansteuern, was der Spieler schon gesehen hat.
	var bekannt: Dictionary = dungeon._visible_cells if art == "gegner" else dungeon._explored_cells
	if zelle.x < 0 or (art != "erkunden" and not bekannt.has(zelle)):
		var grund := _autopilot_ergebnis
		_ziel = {}
		return Loc.pick("Fehler: ", "Error: ") + (grund if not grund.is_empty() else Loc.pick("Ziel unbekannt oder nicht in Sicht.", "Target unknown or not in view."))
	melden(Loc.pick("KI läuft los: %s", "AI heads for: %s") % _ziel["beschreibung"])
	return Loc.pick("ok: unterwegs zu %s", "ok: heading for %s") % _ziel["beschreibung"]


## Denkpause (Spieltest 2026-10-22: zweimal beim Nachdenken erwischt): ohne
## laufenden Autopiloten bewegen sich die Gegner nicht, solange der Held
## steht. `--ki-echtzeit` schaltet das ab.
func denkpause() -> bool:
	return aktiv and _ziel.is_empty() and not _echtzeit


static func _echtzeit_an() -> bool:
	return "--ki-echtzeit" in OS.get_cmdline_args() + OS.get_cmdline_user_args()


## Der Spieler greift selbst zur Tastatur: Autopilot sofort beenden.
func autopilot_stoppen() -> void:
	_ziel_ende(Loc.pick("Spieler übernimmt.", "Player took over."))


func _ziel_ende(grund: String) -> void:
	if _ziel.is_empty():
		return
	_autopilot_ergebnis = "%s: %s" % [_ziel["beschreibung"], grund]
	melden(_autopilot_ergebnis)
	_ziel = {}


## Vom Dungeon jeden Frame gerufen, solange keine Taste gedrückt ist:
## Laufrichtung in Kartenkoordinaten (ZERO = stehen bleiben).
func autopilot_richtung(dungeon: Variant) -> Vector2:
	if not aktiv or _ziel.is_empty():
		return Vector2.ZERO
	if dungeon.get_instance_id() != int(_ziel["szene"]):
		_ziel_ende(Loc.pick("Szene gewechselt.", "Scene changed."))
		return Vector2.ZERO
	var jetzt := Time.get_ticks_msec()
	if jetzt - int(_ziel["start_ms"]) > AUTOPILOT_MAX_MS:
		_ziel_ende(Loc.pick("Zeit abgelaufen.", "Timed out."))
		return Vector2.ZERO
	# Neuer Verfolger? Anhalten, damit die KI entscheiden kann (kämpfen/fliehen).
	# Ist die Party weit überlegen, fliehen alle Gegner — dann kein Halt.
	var feinde: Array = [] if dungeon._ueberlegen() else dungeon._enemies
	for feind: Dictionary in feinde:
		var fid := int(feind["id"])
		if feind.get("jagd", false) and fid not in _ziel["jaeger"] \
				and not (_ziel["art"] == "gegner" and fid == int(_ziel["id"])):
			var archetyp: EnemyArchetype = feind.get("archetype")
			_ziel_ende(Loc.pick("Gegner %d (%s) hat dich entdeckt!", "Enemy %d (%s) spotted you!")
				% [fid, archetyp.display_name if archetyp != null else "?"])
			return Vector2.ZERO
	var ziel := _ziel_zelle(dungeon)
	if ziel.x < 0:
		if _autopilot_ergebnis.is_empty():
			_ziel_ende(Loc.pick("Ziel erreicht.", "Target reached."))
		else:
			_ziel = {}
		return Vector2.ZERO
	var pos: Vector2 = dungeon.player_pos
	if jetzt - int(_ziel["pruef_ms"]) > FEST_MS:
		if pos.distance_to(_ziel["pruef_pos"]) < 4.0:
			_ziel_ende(Loc.pick("Festgesteckt.", "Stuck."))
			return Vector2.ZERO
		_ziel["pruef_pos"] = pos
		_ziel["pruef_ms"] = jetzt
	var map: DungeonMap = dungeon.map
	var hier: Vector2i = dungeon._pos_to_cell(pos)
	var mitte_hier := DungeonMap.cell_center_px(hier)
	if hier == ziel:
		if pos.distance_to(mitte_hier) < 3.0:
			_ziel_ende(Loc.pick("Ziel erreicht.", "Target reached."))
			return Vector2.ZERO
		return mitte_hier - pos
	if _ziel.get("dist_zelle", Vector2i(-9, -9)) != ziel:
		# Um Auslöse-Felder herum, die nicht das Ziel sind (Spieltest 2026-10-23:
		# Mimic auf dem Weg zur Treppe, Treppe auf dem Weg zum Gegner).
		var gesperrt := _ausloese_felder(dungeon, ziel)
		gesperrt.erase(hier)
		var umweg := _wege(map, ziel, gesperrt)
		_ziel["dist"] = umweg if umweg.has(hier) else map.distances_from(ziel)
		_ziel["dist_zelle"] = ziel
	var dist: Dictionary = _ziel["dist"]
	if not dist.has(hier):
		_ziel_ende(Loc.pick("Kein Weg dorthin.", "No path there."))
		return Vector2.ZERO
	var naechste := hier
	for schritt in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var kandidat: Vector2i = hier + schritt
		if dist.has(kandidat) and int(dist[kandidat]) < int(dist[naechste]):
			naechste = kandidat
	# Richtung zur Nachbarzelle, quer dazu zurück auf die Spurmitte — so
	# bleibt der Held nicht an Wandecken hängen.
	var richtung := Vector2(naechste - hier) * float(DungeonMap.TILE_SIZE)
	var versatz := mitte_hier - pos
	if richtung.x != 0.0:
		richtung.y = versatz.y * 2.0
	else:
		richtung.x = versatz.x * 2.0
	return richtung


## Felder, deren Berührung etwas auslöst (Treppe, Boss, Truhen, Tresor) —
## außer dem Ziel selbst.
func _ausloese_felder(dungeon: Variant, ziel: Vector2i) -> Dictionary:
	var map: DungeonMap = dungeon.map
	var felder := {}
	if map.stairs_cell.x >= 0:
		felder[map.stairs_cell] = true
	if dungeon._boss_alive and map.boss_cell.x >= 0:
		felder[map.boss_cell] = true
	for truhe: Dictionary in dungeon._chests:
		felder[dungeon._pos_to_cell(truhe["pos"])] = true
	if not dungeon._tresor.is_empty():
		felder[dungeon._pos_to_cell(dungeon._tresor["pos"])] = true
	felder.erase(ziel)
	return felder


## BFS-Distanzen zum Ziel wie DungeonMap.distances_from, aber ohne gesperrte Felder.
static func _wege(map: DungeonMap, start: Vector2i, gesperrt: Dictionary) -> Dictionary:
	var dist := {start: 0}
	var schlange: Array[Vector2i] = [start]
	var kopf := 0
	while kopf < schlange.size():
		var aktuell := schlange[kopf]
		kopf += 1
		for richtung in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var weiter: Vector2i = aktuell + richtung
			if map.is_floor(weiter) and not dist.has(weiter) and not gesperrt.has(weiter):
				dist[weiter] = dist[aktuell] + 1
				schlange.append(weiter)
	return dist


## Zielzelle des Autopiloten; (-1, -1) = erreicht oder weg (dann steht der
## Grund ggf. schon in _autopilot_ergebnis).
func _ziel_zelle(dungeon: Variant) -> Vector2i:
	var map: DungeonMap = dungeon.map
	var weg := Vector2i(-1, -1)
	var id := int(_ziel["id"])
	match String(_ziel["art"]):
		"gegner":
			for feind: Dictionary in dungeon._enemies:
				if int(feind["id"]) == id:
					return dungeon._pos_to_cell(feind["pos"])
		"truhe":
			for truhe: Dictionary in dungeon._chests:
				if int(truhe["id"]) == id:
					return dungeon._pos_to_cell(truhe["pos"])
		"ereignis":
			for ereignis: Dictionary in dungeon._events:
				if int(ereignis["id"]) == id:
					# Schreine verschwinden beim Benutzen; der Opferstein bleibt
					# stehen, bis man [E] drückt — dort genügt Ankommen.
					return dungeon._pos_to_cell(ereignis["pos"])
		"portal":
			# Ein [E]-Ereignis: ankommen, dann taste "interagieren".
			return _portal_zelle(dungeon)
		"treppe":
			if map.stairs_cell.x >= 0 and dungeon._explored_cells.has(map.stairs_cell):
				return map.stairs_cell
		"boss":
			if dungeon._boss_alive and dungeon._explored_cells.has(map.boss_cell):
				return map.boss_cell
		"tresor":
			if not dungeon._tresor.is_empty():
				return dungeon._pos_to_cell(dungeon._tresor["pos"])
		"erkunden":
			return _naechstes_unerkundetes(dungeon)
	return weg


## Zelle des schon erkundeten Portals dieser Ebene, sonst (-1, -1).
func _portal_zelle(dungeon: Variant) -> Vector2i:
	for ereignis: Dictionary in dungeon._events:
		if int(ereignis["type"]) == DungeonGenerator.EventType.PORTAL:
			var zelle: Vector2i = dungeon._pos_to_cell(ereignis["pos"])
			if dungeon._explored_cells.has(zelle):
				return zelle
	return Vector2i(-1, -1)


## Nächstes erreichbares, noch nie gesehenes Feld (Breitensuche vom Helden).
## Sobald das bisherige Erkundungsziel in Sicht kommt, ist der Schritt fertig.
func _naechstes_unerkundetes(dungeon: Variant) -> Vector2i:
	var erkundet: Dictionary = dungeon._explored_cells
	if _ziel.has("erkundungs_zelle"):
		var bisher: Vector2i = _ziel["erkundungs_zelle"]
		if not erkundet.has(bisher):
			return bisher
		# Ziel gesehen: weiter zum nächsten Feld, solange nichts Neues auftaucht
		# (Gegner, Truhe, Ereignis, Treppe, Boss) — im Boss-Gang sonst ein Feld pro Schritt.
		if _erkundungs_lage(dungeon) != _ziel.get("erkundungs_lage") or int(_ziel.get("erkundungs_runden", 0)) >= 60:
			_ziel_ende(Loc.pick("Neues Gebiet in Sicht.", "New area in view."))
			return Vector2i(-1, -1)
		_ziel["erkundungs_runden"] = int(_ziel.get("erkundungs_runden", 0)) + 1
		_ziel.erase("erkundungs_zelle")
	var map: DungeonMap = dungeon.map
	var start: Vector2i = dungeon._pos_to_cell(dungeon.player_pos)
	var dist := map.distances_from(start)
	var beste := Vector2i(-1, -1)
	var beste_weg := 1 << 30
	for zelle in dist:
		if not erkundet.has(zelle) and int(dist[zelle]) < beste_weg:
			beste = zelle
			beste_weg = int(dist[zelle])
	if beste.x < 0:
		_autopilot_ergebnis = Loc.pick("Diese Ebene ist komplett erkundet.", "This floor is fully explored.")
		return beste
	if not _ziel.has("erkundungs_lage"):
		_ziel["erkundungs_lage"] = _erkundungs_lage(dungeon)
	_ziel["erkundungs_zelle"] = beste
	return beste


## Was der Held schon kennt, als Vergleichswert: Wird es mehr, hält „erkunden“ an.
func _erkundungs_lage(dungeon: Variant) -> Array:
	var erkundet: Dictionary = dungeon._explored_cells
	var sichtbar: Dictionary = dungeon._visible_cells
	var feinde := 0
	for feind: Dictionary in dungeon._enemies:
		if sichtbar.has(dungeon._pos_to_cell(feind["pos"])):
			feinde += 1
	var objekte := 0
	for truhe: Dictionary in dungeon._chests:
		if erkundet.has(dungeon._pos_to_cell(truhe["pos"])):
			objekte += 1
	for ereignis: Dictionary in dungeon._events:
		if erkundet.has(dungeon._pos_to_cell(ereignis["pos"])):
			objekte += 1
	var map: DungeonMap = dungeon.map
	return [feinde, objekte, erkundet.has(map.stairs_cell), erkundet.has(map.boss_cell)]


# --- Helfer ----------------------------------------------------------------------

func _gs() -> Variant:
	return get_node_or_null(^"/root/GameState")


static func _ohne_bbcode(text: String) -> String:
	# Nur BBCode-Tags entfernen — Tastenhinweise wie „[E]“ bleiben stehen.
	var regex := RegEx.create_from_string("\\[/?(b|i|u|s|color|bgcolor|font|font_size|outline_size|outline_color|url|center|right|wave|shake|rainbow|pulse|img|code)\\b[^\\]]*\\]")
	return regex.sub(text, "", true)
