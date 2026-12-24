extends Node
## Autoload "Net": Co-op im DQ9-Stil. Ein Gast tritt der Welt des Hosts bei
## und bringt seinen EIGENEN Helden aus seinem eigenen Spielstand mit — der
## Held belegt beim Host einen freien Party-Slot, solange die Session läuft,
## und wird NIE in den Spielstand des Hosts geschrieben.
##
## Technik: ENet-Direktverbindung (LAN/Direkt-IP) mit UPnP-Versuch fürs
## Port-Forwarding — bewusst OHNE Relay-Server. Nachrichten sind JSON-Pakete
## {"t": Typ, "d": Daten} auf Kanal 0 (zuverlässig). Rundenbasiert = kein
## Echtzeit-Sync nötig, ein Nachrichtenprotokoll reicht.
##
## Beute-Regel (Design-Entscheidung): Der Gast nimmt XP/Gold/Items/
## Materialien mit nach Hause (Nachricht "gains" » eigener Spielstand). Der
## Lauf im Dungeon gehört dem Host und wird beim Gast nie gespeichert.
##
## Orte: Der Haupt-Dungeon ist bei allen gleich (HauptDungeon); übers Netz geht
## nur, WO jemand steht. Diese Ort-ID ist auf einer Haupt-Ebene ihr Index, in
## einer Portal-Karte PORTAL_ORT_BASIS + Nummer. In den Nachrichten heißt sie
## weiter "floor". Portal-Karten würfelt nur der Host und schickt sie mit.
##
## Alles vom Netz ist fremde Eingabe: JSON kennt nur Kommazahlen, und Typen
## können falsch sein. Gelesen wird deshalb über _zahl/_wahr/_text/_liste und
## _form_passt, nie mit int(...) direkt auf dem Paket.

signal roster_changed
signal guest_joined(guest_name: String)
signal guest_left(guest_name: String)
signal join_accepted
signal join_rejected(reason: String)
signal session_ended
signal gains_received(gains: Dictionary)
## Der Host hat seinen Dungeon betreten » „Dungeon von (Spielername)“.
## ebene = Index der Haupt-Ebene ab 0.
signal dungeon_offered(host: String, ebene: int)
## Der Gast hat den Zustand erhalten und steht im Dungeon des Hosts.
signal dungeon_joined
## Host und Gast: Die Gruppe ist in einer Portal-Karte (GameState ist schon
## umgestellt; die Dungeon-Szene lädt Net danach neu).
signal portal_gestartet(ort_id: int)
## Host und Gast: Der Host hat die Portal-Karte verlassen.
signal portal_beendet(ort_id: int)
## Der Host hat Welt-Fortschritt geschickt (besiegte Gegner, Truhen, Events).
signal run_updated
## Gast-Seite: Der Host hat einen Kampf begonnen/beendet (Info-Anzeige).
signal coop_battle_started(data: Dictionary)
signal coop_battle_ended(data: Dictionary)
## Alles, was Net nicht selbst behandelt (Kampf-Beitritt — kommende
## Ausbaustufe), landet hier.
signal message_received(peer_id: int, type: String, data: Dictionary)
## Bereit-Abstimmung (Treppe, Boss, Portal …): geöffnet/aktualisiert bzw. beendet.
signal abstimmung_geaendert(daten: Dictionary)
signal abstimmung_beendet(daten: Dictionary)

const DEFAULT_PORT := 7777
const MAX_GUESTS := 3  # Party-Größe 4 = eigener Held + bis zu 3 Gäste
## 2: Präsenz mit Ort (Stadt), Blick, Ausrüstung, Gebäude
## 3: Helden-Inventare — der Gast-Held bringt sein Inventar mit ("items" im
##    Helden-Paket), der Host nimmt Kampf-Items nur noch daraus
## 4: Wandel-Affixe (neue Affix-IDs „wandel_…“ auf der Ausrüstung der Helden)
## 5: Ein Haupt-Dungeon: Ort-ID statt Karte, dungeon_* statt map_*,
##    Welt-Prüfsumme im hello, Portale, state_request, Beute ohne Karten
## 6: Zehn große Bosse mit Namen: feste Bosse auf Ebene 15 bis 150, Zustand
##    ihrer Regel und eigene Gestalt im Kampfstand
## 7: Von Hand gesetzte Ebenen (HauptDungeon.VORGABEN): Labyrinth auf Ebene 5,
##    Verfluchter Bock auf 6, Arena auf 14, dazu gestaffelte Rollen
## 8: Schadensvorschau für den Gast (cmd_vorschau, vorschau), Schadensfaktor im
##    Taumeln im Kampfstand, neue Regeln und Werte großer Bosse
## 9: Große Bosse ab Ebene 30 neu eingestellt (Leben, Schaden, Dornengrenze)
const PROTOCOL_VERSION := 9

## Ort-ID der Präsenz ("floor"): >= 0 Ebene des Haupt-Dungeons (Index), ab
## PORTAL_ORT_BASIS eine Portal-Karte, -1 = weg, ORT_STADT = auf dem Stadtplatz.
## Stadt-Positionen gehen in Welteinheiten × STADT_PX über die Leitung (die
## Drossel rechnet in Pixeln).
const ORT_STADT := -2
const PORTAL_ORT_BASIS := 1000000  ## gespiegelt in GameState.PORTAL_ORT_BASIS
const STADT_PX := 32.0
## Ausrüstung (Figur) geht nur bei Änderung mit — und spätestens so oft neu.
const AUSRUESTUNG_ALLE_MS := 3000
## Gäste, die nach dem Verbinden nie ihr "hello" schicken, fliegen raus.
const HELLO_TIMEOUT_MS := 10000
## So lange wartet ein Gast nach der Abstimmung auf die Portal-Karte des Hosts.
const PORTAL_FRIST_MS := 8000
## So lange gilt der Ort, den der Host einem Gast gegeben hat, gegen dessen
## noch unterwegs befindliche alte Meldungen (_ort_setzen).
const ORT_FRIST_MS := 8000

## Antworten von portal_anfragen.
const PORTAL_ALLEIN := 0       ## niemand sonst am Ort: selbst betreten
const PORTAL_ABSTIMMUNG := 1   ## es wird abgestimmt, weiter geht es mit portal_gestartet
const PORTAL_HOST_FEHLT := 2   ## der Host steht nicht an diesem Ort

const EBENEN_ID_FAKTOR := 1000  ## wie dungeon_scene.FLOOR_ID_OFFSET

const DUNGEON_SCENE := "res://scenes/dungeon/dungeon_scene.tscn"
const BATTLE_SCENE := "res://scenes/battle/battle_scene.tscn"

enum Role { OFFLINE, HOST, GUEST }

var role := Role.OFFLINE

## UPnP-Ergebnis für die Lobby-Anzeige (wird vom Worker-Thread befüllt).
var upnp_status := ""
var external_address := ""

## Rosteransicht (Name, Level, Gast?) — beim Host live, beim Gast per
## "roster"-Nachricht gespiegelt.
var roster: Array = []

## Im Test abschaltbar, damit "gains" nicht den echten Spielstand schreibt.
var autosave := true

## Mitspieler-Positionen: Helden-Name » {"pos": Vector2, "floor": int,
## "tile", "blick" (Rad), "aus" (Ausrüstung, FigurenBau), "drin" (Kennung eines
## betretenen Stadt-Gebäudes oder ""), "daten" (letzte Meldung, zum
## Weiterreichen)}. floor: Ort-ID (Dungeon, Portal-Karte oder ORT_STADT).
var remote_players: Dictionary = {}

## Gast: laufender Host-Kampf, in dem MEIN Held mitkämpft ({} = keiner).
## Kommt "battle_started" an, während der Gast gerade nicht im Dungeon ist
## (Inventar, Treppe), holt ihn die Dungeon-Szene beim Zurückkommen hinein —
## sonst wartete der Host ewig auf seine Wahl (Prüfung 2026-11-09).
var laufender_kampf: Dictionary = {}

## Gast: true, sobald der Host seinen Dungeon verlassen hat — die Dungeon-
## Szene wirft den Gast dann sauber raus (Net räumt current_run nie selbst
## weg, damit einer laufenden Szene nicht der Boden unter den Füßen fehlt).
var coop_run_closed := false

## Laufende Bereit-Abstimmung ({} = keine): {"id", "art", "floor" (Ort-ID),
## "von", "teilnehmer": [Namen], "ja": [Namen], "event_id" (nur Portal, sonst
## -1)} — der Host führt sie.
var abstimmung: Dictionary = {}
var _abstimmung_naechste := 1

## Prüfsumme der eigenen Welt fürs hello; -1 = beim Hosten bzw. Beitreten aus
## HauptDungeon holen. Im Selbsttest vorher setzbar (Ablehnung prüfen).
var welt_pruefsumme := -1

## Wo der eigene Held zuletzt gemeldet wurde (Ort-ID). Anders als _pos_last_floor
## setzt praesenz_erneuern sie nicht zurück.
var _mein_ort := -99
## Dazu die Stelle: Dort steht der Held nach einer Portal-Karte wieder.
var _meine_pos := Vector2.ZERO
## Gast: Ort-ID des Hosts (-1 = nicht im Dungeon) und der Name, unter dem er
## seine Position meldet.
var host_ort := -1
var _host_meldename := ""

## Host: laufende Portal-Karte (Ort-ID, -1 = keine), ihr Ereignis und ob ihr
## Boss schon besiegt ist. Nummer = Index der Haupt-Ebene, wie allein in der
## Dungeon-Szene: Je Ebene gibt es ein Portal, sie ist also je Lauf eindeutig.
var _portal_ort := -1
var _portal_event := -1
var _portal_erfolg := false
## Host: zuletzt gesuchtes Portal (_portal_id): [Ebene, Lauf-Seed] und Ebenen-ID.
var _portal_id_fuer := [-1, 0]
var _portal_id_wert := -1
## Host: das zuletzt gemeldete Angebot (_angebot_daten).
var _angebot_zuletzt: Dictionary = {}

## Gast: Die Abstimmung über ein Portal ist durch, die Karte des Hosts steht
## noch aus; bis zu diesem Zeitpunkt (0 = wartet nicht).
var _portal_frist_ms := 0
## Gast: Beitritt angefragt, Antwort steht aus.
var _beitritt_offen := false
## Gast: [Ort-ID, Ebene darin], für die der Stand des Hosts zuletzt angefragt wurde.
var _stand_fuer := Vector2i(-1, -1)
## Gast: Die letzte Anfrage ergab, dass der Host woanders steht.
var _folgen_offen := false

var _enet: ENetConnection
## Host: peer_id » {"peer": ENetPacketPeer, "name": String,
## "hero": Combatant|null, "joined_ms": int}. hero == null = Handshake offen.
var _guests: Dictionary = {}
var _next_peer_id := 1

## Gast: Verbindung zum Host + der mitgebrachte Held (fürs XP-Heimtragen).
var _server_peer: ENetPacketPeer
var _my_hero_name := ""
## Session-Name beim Host (kann bei Namens-Kollision einen Beinamen
## tragen — Positionen/Roster laufen darüber, XP-Heimnahme über den
## LOKALEN Namen _my_hero_name).
var _net_name := ""
var _my_hero_tile := -1
var _willkommen := false  ## Gast: Der Host hat ihn aufgenommen ("welcome")
var _hello_sent := false

var _upnp_thread: Thread
var _upnp_mapped_port := -1

## Positions-Drossel: max. ~8 Updates/s und nur bei echter Bewegung.
var _pos_last_sent_ms := 0
var _pos_last := Vector2.INF
var _pos_last_floor := -99
var _pos_last_drin := ""
var _aus_last_ms := -100000
var _aus_last := ""

var _offer_layer: CanvasLayer
## Gibt die Fokus-Sperre des Beitrittsangebots wieder frei (UiTheme.fokus_einsperren).
var _offer_freigeben := Callable()
## Dauerhafter „Beitreten“-Knopf unten rechts, solange der Host-Dungeon offen ist
## (Angebot weggeklickt ≠ Chance vertan).
var _join_layer: CanvasLayer
## Gast: aktuell offener Dungeon des Hosts ({"host", "ebene", "in_portal"},
## leer = keiner).
var _offener_dungeon: Dictionary = {}

## GameState.BeuteWeg.WARTET (Net greift auf GameState nur über _game_state() zu).
const BEUTE_WARTET := 1
const BEUTE_VERKAUFT := 2

## Im Selbsttest injizierbar; im Spiel das GameState-Autoload.
var _gs: Node


func _game_state() -> Node:
	if _gs == null:
		_gs = get_node_or_null("/root/GameState")
	return _gs


func is_online() -> bool:
	return role != Role.OFFLINE


## Öffentliche (globale) IPv6 dieses Rechners, falls vorhanden — für
## Hosts ohne eigene IPv4 (DS-Lite): Diese Adresse kann der Mitspieler
## direkt eintippen, wenn sein Anschluss ebenfalls IPv6 spricht.
func public_ipv6() -> String:
	for address in IP.get_local_addresses():
		# Global Unicast (2000::/3) — keine link-local (fe80) / ULA (fd..).
		if ":" in address and (address.begins_with("2") or address.begins_with("3")):
			return address
	return ""


func is_guest() -> bool:
	return role == Role.GUEST


func my_hero_name() -> String:
	return _net_name if role == Role.GUEST else _host_name()


## Porträt des eigenen Helden (Gast: der mitgebrachte Held).
func my_hero_sprite() -> Texture2D:
	var gs := _game_state()
	if gs != null:
		for member in gs.party:
			if member.display_name == _my_hero_name:
				return member.sprite
	return SpriteLib.tile(_my_hero_tile) if _my_hero_tile >= 0 \
		else SpriteLib.hero(_my_hero_name)


## Gast: der mitgebrachte Held als LOKALES Original — für Skill-Listen der
## Co-op-Kampfansicht (der HP/MP-Stand im Kampf kommt vom Host).
func my_local_hero() -> Combatant:
	var gs := _game_state()
	if gs == null:
		return null
	for member in gs.party:
		if member.display_name == _my_hero_name:
			return member
	return null


# --- Host --------------------------------------------------------------------

func host_game(port := DEFAULT_PORT, try_upnp := true) -> bool:
	if role != Role.OFFLINE:
		stop()
	_welt_bereitstellen()  # vor dem Verbinden: der erste Aufruf rechnet länger
	_enet = ENetConnection.new()
	# "*" bindet Dual-Stack (IPv4 + IPv6): Gäste können auch über die
	# öffentliche IPv6 kommen — der Ausweg für Anschlüsse ohne eigene
	# IPv4 (DS-Lite/CGNAT), ganz ohne Relay oder VPN-Tools.
	var err := _enet.create_host_bound("*", port, MAX_GUESTS)
	if err != OK:
		err = _enet.create_host_bound("0.0.0.0", port, MAX_GUESTS)
	if err != OK:
		_enet = null
		upnp_status = Loc.pick("Port %d konnte nicht geöffnet werden.",
			"Could not open port %d.") % port
		return false
	role = Role.HOST
	_guests.clear()
	_refresh_roster()
	upnp_status = Loc.pick("Warte auf Mitspieler …", "Waiting for players …")
	external_address = ""
	if try_upnp:
		_start_upnp(port)
	return true


## Für die Kampf-/Dungeon-Slices: Beute-Paket an einen Gast schicken —
## {"xp": int, "gold": int, "materials": {id: n}, "items": [ItemInstance-Dicts]}.
## Nach einem Boss dazu "boss": true, "boss_ebene" (Index der Haupt-Ebene) und
## "portal" (true = Boss einer Portal-Karte, zählt nicht für den Einstieg).
func award_guest(peer_id: int, gains: Dictionary) -> void:
	if role != Role.HOST or not _guests.has(peer_id):
		return
	var paket := gains.duplicate()
	var gs := _game_state()
	if bool(gains.get("boss", false)) and gs != null and not gs.current_run.is_empty():
		# Wo der Boss stand: Dort gilt er beim Gast sofort als besiegt.
		paket["ort"] = gs.ort_id_aktuell()
		paket["lokal"] = int(gs.current_run.get("floor", 0))
	_send(_guests[peer_id]["peer"], "gains", paket)


func guest_ids() -> Array:
	var out: Array = []
	for peer_id in _guests:
		if _guests[peer_id]["hero"] != null:
			out.append(peer_id)
	return out


func guest_name(peer_id: int) -> String:
	if _guests.has(peer_id):
		return _guests[peer_id]["name"]
	return ""


func guest_hero(peer_id: int) -> Combatant:
	return _guests.get(peer_id, {}).get("hero")


## Host: Gäste, deren SPIELER gerade an diesem Ort steht (Ort-ID, siehe
## GameState.ort_id_aktuell) — nur deren Helden werden in Kämpfe hineingezogen
## (Design-Regel).
func guests_on_floor(floor_index: int) -> Array:
	var out: Array = []
	for peer_id in _guests:
		var info: Dictionary = _guests[peer_id]
		if info["hero"] == null:
			continue
		var presence: Dictionary = remote_players.get(info["name"], {})
		if int(presence.get("floor", -99)) == floor_index:
			out.append(peer_id)
	return out


func _welt_bereitstellen() -> void:
	if welt_pruefsumme < 0:
		welt_pruefsumme = HauptDungeon.pruefsumme()


# --- Gast --------------------------------------------------------------------

## Verbindet zum Host und bringt `hero` mit (wird serialisiert übertragen;
## das lokale Original bleibt unberührt im eigenen Spielstand).
func join_game(ip: String, port: int, hero: Combatant) -> bool:
	if role != Role.OFFLINE:
		stop()
	if hero == null:
		return false
	_welt_bereitstellen()  # vor dem Verbinden: der erste Aufruf rechnet länger
	_enet = ENetConnection.new()
	var err := _enet.create_host(1)
	if err != OK:
		_enet = null
		return false
	_server_peer = _enet.connect_to_host(ip, port)
	if _server_peer == null:
		_enet.destroy()
		_enet = null
		return false
	role = Role.GUEST
	_my_hero_name = hero.display_name
	_net_name = hero.display_name
	_my_hero_tile = hero.portrait_tile
	_hello_sent = false
	# Das hello wird erst nach EVENT_CONNECT geschickt — bis dahin gemerkt.
	set_meta(&"pending_hero", hero.to_dict())
	return true


## Nachricht an den Host (Gast-Seite) — für kommende Ausbaustufen.
func send_to_host(type: String, data: Dictionary) -> void:
	if role == Role.GUEST and _server_peer != null:
		_send(_server_peer, type, data)


## Nachricht an einen oder alle Gäste (Host-Seite).
func send_to_guest(peer_id: int, type: String, data: Dictionary) -> void:
	if role == Role.HOST and _guests.has(peer_id):
		_send(_guests[peer_id]["peer"], type, data)


func broadcast(type: String, data: Dictionary) -> void:
	if role != Role.HOST:
		return
	for peer_id in _guests:
		if _guests[peer_id]["hero"] != null:
			_send(_guests[peer_id]["peer"], type, data)


# --- Dungeon teilen & Welt-Sync ---------------------------------------------------

## Host: Ein Lauf beginnt (GameState.start_run) » Angebot an alle Gäste.
func notify_dungeon_opened() -> void:
	if role != Role.HOST:
		return
	var gs := _game_state()
	if gs == null or gs.current_run.is_empty():
		return
	_portal_vergessen()
	_angebot_zuletzt = _angebot_daten(gs)
	broadcast("dungeon_opened", _angebot_zuletzt)


## Host: Der Lauf ist zu Ende (GameState.clear_run), auch aus einem Portal heraus.
func notify_dungeon_closed() -> void:
	if role != Role.HOST:
		return
	if not abstimmung.is_empty():
		_abstimmung_beenden(false, "")
	_portal_vergessen()
	_angebot_zuletzt = {}
	broadcast("dungeon_closed", {})
	dungeon_praesenz_loeschen()


## Host: Welt-Fortschritt (besiegte Gegner, Boss) an alle Gäste — kleine
## Listen, darum einfach komplett schicken. Die Dungeon-Szene ruft das bei
## jedem Start: Hat der Host inzwischen eine Portal-Karte betreten oder
## verlassen oder die Ebene gewechselt, erfahren es die Gäste hier.
func notify_run_update() -> void:
	if role != Role.HOST:
		return
	var gs := _game_state()
	if gs == null or gs.current_run.is_empty():
		return
	_portal_abgleichen(gs)
	_angebot_abgleichen(gs)
	broadcast("run_update", _run_state_data(gs))


## Gast: dem Dungeon des Hosts beitreten (Antwort kommt als "dungeon_state";
## steht der Host in einer Portal-Karte, bleibt es beim Angebot).
func request_dungeon_join() -> void:
	if role != Role.GUEST:
		return
	held_abgleichen()
	_beitritt_offen = true
	send_to_host("join_dungeon", {})


## Gast: den eigenen Helden beim Host auf den aktuellen Stand bringen
## (Punkte, Ausrüstung, Skills, Inventar) — beim Beitritt, beim Betreten des
## Dungeons, vor jedem Kampf und nach dem Umpacken von Tränken. Vorher blieb
## beim Host die Momentaufnahme vom Verbinden, und Skill-Nummern zeigten auf
## alte Skills (Prüfung 2026-11-09).
func held_abgleichen() -> void:
	if role != Role.GUEST:
		return
	var held := my_local_hero()
	if held != null:
		send_to_host("hero_sync", {"hero": held.to_dict()})


## Gast: Dungeon des Hosts verlassen (Esc / eigener Entschluss), auch aus einer
## Portal-Karte: Der Lauf des Hosts verfällt beim Gast ganz, der eigene ist wieder da.
func leave_map() -> void:
	_portal_praemie_sichern()
	var gs := _game_state()
	if gs != null and gs.coop_guest_run:
		gs.koop_lauf_beenden()
	if role == Role.GUEST:
		_ort_fest_melden()
	laufender_kampf = {}
	coop_run_closed = false
	abstimmung = {}  # der Host nimmt den Spieler heraus, sobald die Meldung da ist
	_portal_frist_ms = 0
	_folgen_offen = false
	_stand_fuer = Vector2i(-1, -1)
	_mein_ort = -1
	dungeon_praesenz_loeschen()
	praesenz_erneuern()
	# Der Dungeon des Hosts ist womöglich weiter offen » Wiedereinstieg anbieten.
	_show_join_button()


## Jeden Frame von Dungeon und Stadt gerufen — Net drosselt selbst
## (max. ~12/s, nur bei Bewegung, Orts- oder Gebäudewechsel). `blick` =
## Drehung der Figur (Rad), `drin` = betretenes Stadt-Gebäude ("" = draußen).
## floor_index ist die Ort-ID (GameState.ort_id_aktuell, ORT_STADT oder -1).
func update_presence(pos: Vector2, floor_index: int, blick := 0.0, drin := "") -> void:
	if role == Role.OFFLINE:
		return
	_meine_pos = pos
	if floor_index != _mein_ort:
		_mein_ort = floor_index
		if role == Role.HOST:
			_ort_gemeldet(my_hero_name(), floor_index)
	if role == Role.GUEST:
		_stand_anfordern(floor_index)
	var now := Time.get_ticks_msec()
	var gleich_ort := floor_index == _pos_last_floor and drin == _pos_last_drin
	if gleich_ort and now - _pos_last_sent_ms < 80:
		return
	if gleich_ort and pos.distance_to(_pos_last) < 2.0:
		return
	_pos_last_sent_ms = now
	_pos_last = pos
	_pos_last_floor = floor_index
	_pos_last_drin = drin
	var data := {"name": my_hero_name(), "floor": floor_index,
		"x": pos.x, "y": pos.y, "tile": _my_portrait_tile(), "blick": blick, "drin": drin}
	# Ausrüstung (Figur) nur bei Änderung oder alle paar Sekunden mitschicken.
	var aus := _meine_ausruestung()
	var aus_text := JSON.stringify(aus)
	if aus_text != _aus_last or now - _aus_last_ms >= AUSRUESTUNG_ALLE_MS:
		data["aus"] = aus
		_aus_last = aus_text
		_aus_last_ms = now
	if role == Role.GUEST:
		send_to_host("pos", data)
	else:
		data["host"] = true  # daran erkennt der Gast, wo der Host steht (host_ort)
		broadcast("pos", data)


## Die nächste update_presence-Meldung geht sofort raus (samt Ausrüstung),
## z. B. wenn ein neuer Gast dazukommt oder eine Szene neu startet.
func praesenz_erneuern() -> void:
	_pos_last = Vector2.INF
	_pos_last_floor = -99
	_aus_last = ""


## Der eigene Held (Gast: der mitgebrachte, sonst der erste der Party).
func mein_held() -> Combatant:
	if role == Role.GUEST:
		return my_local_hero()
	var gs := _game_state()
	if gs != null and not gs.party.is_empty():
		return gs.party[0]
	return null


func _meine_ausruestung() -> Dictionary:
	var held := mein_held()
	return FigurenBau.ausruestung_von(held) if held != null else {}


## Porträt-Tile fürs Zeichnen des eigenen Avatars bei den Mitspielern.
func _my_portrait_tile() -> int:
	if role == Role.GUEST:
		return _my_hero_tile
	var gs := _game_state()
	if gs != null and not gs.party.is_empty():
		return gs.party[0].portrait_tile
	return -1


func _angebot_daten(gs: Node) -> Dictionary:
	return {"host": _host_name(), "ebene": gs.haupt_ebene(), "in_portal": gs.im_portal(),
		"run_seed": int(gs.current_run.get("run_seed", 0))}


## Host: Ebene oder Portal-Stand haben sich seit dem letzten Angebot geändert »
## still nachmelden ("still": kein neues Fenster beim Gast).
func _angebot_abgleichen(gs: Node) -> void:
	var angebot := _angebot_daten(gs)
	if angebot == _angebot_zuletzt:
		return
	_angebot_zuletzt = angebot
	var still := angebot.duplicate()
	still["still"] = true
	broadcast("dungeon_opened", still)


func _run_state_data(gs: Node) -> Dictionary:
	# "opened" (Truhen) wird bewusst NICHT geteilt: Truhen sind PRO SPIELER —
	# jeder darf sie öffnen, ohne sie dem anderen wegzunehmen (Spieltest).
	var run: Dictionary = gs.current_run
	return {
		# Ort des Hosts: Der Welt-Zustand (besiegte Gegner, Boss) gilt nur dort.
		# "lokal" ist die Ebene innerhalb des Orts (Portal-Karten haben mehrere).
		"floor": gs.ort_id_aktuell(),
		"lokal": int(run.get("floor", 0)),
		"ebene": gs.haupt_ebene(),
		"in_portal": gs.im_portal(),
		"run_seed": int(run.get("run_seed", 0)),
		"defeated": run.get("defeated", []),
		"boss_defeated": run.get("boss_defeated", false),
		# Dynamische Gegner: der Host würfelt, die Gäste übernehmen den Bestand.
		"gegner_by_floor": run.get("gegner_by_floor", {}),
		"portale": _benutzte_portale(gs),
	}


## Host: Das Portal seiner Haupt-Ebene, wenn es verbraucht ist (Liste mit
## höchstens einer Ebenen-ID). Aus dem Lauf gelesen, damit es auch nach dem Laden
## stimmt. Die übrigen benutzten Ereignisse gehen Gäste nichts an.
func _benutzte_portale(gs: Node) -> Array:
	var benutzt := _liste(gs.current_run.get("events_used"))
	if gs.im_portal() or benutzt.is_empty():
		return []
	var id := _portal_id(gs)
	return [id] if id >= 0 and id in benutzt else []


## Ebenen-ID des Portals auf der Haupt-Ebene des Hosts, -1 = keins. Seine Nummer
## steht nur in der gebauten Ebene; sie wird je Ebene einmal gebaut.
func _portal_id(gs: Node) -> int:
	var ebene: int = gs.haupt_ebene()
	var run_seed := int(gs.current_run.get("run_seed", 0))
	var karte: Variant = gs.current_run.get("card")
	if not karte is DungeonCard or not DungeonPortale.hat_portal(ebene, run_seed):
		return -1
	if _portal_id_fuer != [ebene, run_seed]:
		_portal_id_fuer = [ebene, run_seed]
		_portal_id_wert = -1
		for event in DungeonGenerator.generate(karte, ebene, -1, -1, run_seed).events:
			if event["type"] == DungeonGenerator.EventType.PORTAL:
				_portal_id_wert = ebene * EBENEN_ID_FAKTOR + int(event["id"])
	return _portal_id_wert


## Gast: dem Dungeon des Hosts beitreten. Die Ebene baut er selbst (sie ist bei
## allen gleich), der Lauf-Seed legt die Portale fest.
func _apply_dungeon_state(data: Dictionary) -> void:
	var gs := _game_state()
	if gs == null or not _beitritt_offen:
		return  # nicht (mehr) angefragt, z. B. zweimal gedrückt
	_beitritt_offen = false
	var ort := _zahl(data.get("floor"), -1)
	var run_seed := _zahl(data.get("run_seed"))
	if ort < 0 or ort >= PORTAL_ORT_BASIS or run_seed <= 0 or run_seed > 0xFFFFFFFF:
		_ort_fest_melden()  # der Host hält den Gast sonst für beigetreten
		_show_join_button()
		return
	# Schon in diesem Lauf (dem Host hinterher): Die Bilanz des Besuchs läuft weiter.
	var bilanz: Variant = null
	if _im_host_dungeon() and int(gs.current_run.get("run_seed", 0)) == run_seed:
		bilanz = gs.current_run.get("bilanz")
	var run: Dictionary = gs.lauf_dict_neu(ort, run_seed)
	if bilanz is Dictionary:
		run["bilanz"] = bilanz
	gs.koop_lauf_beginnen(run)  # eigener Run wird beiseitegelegt, nicht gelöscht
	coop_run_closed = false
	host_ort = ort
	_portal_frist_ms = 0
	_folgen_offen = false
	_stand_fuer = Vector2i(-1, -1)
	_apply_run_state(data)
	dungeon_joined.emit()
	if is_inside_tree():
		# Die Blende wie GameState über den Baum geholt, nicht beim Autoload-Namen genannt.
		var blende := get_node("/root/Blende")
		blende.zu(DUNGEON_SCENE, blende.Art.ORT)


func _apply_run_state(data: Dictionary) -> void:
	var gs := _game_state()
	# Nur im Lauf des Hosts: Der eigene Lauf eines Gasts, der gerade nicht
	# mitspielt, geht die Meldungen des Hosts nichts an.
	if gs == null or not gs.coop_guest_run or coop_run_closed or gs.current_run.is_empty():
		return
	var run: Dictionary = gs.current_run
	# Welt-Zustand des Hosts gilt nur an SEINEM Ort — steht der Gast
	# woanders, behält er seinen eigenen (sonst verschwand z. B. sein Boss).
	var mein_lokal := int(run.get("floor", 0))
	var ort := _zahl(data.get("floor"), -1)
	var lokal := _zahl(data.get("lokal"), mein_lokal)
	if ort != gs.ort_id_aktuell() or lokal != mein_lokal:
		if _wahr(data.get("antwort")):
			_folgen_offen = true
		if _folgen_offen:
			_dem_host_folgen(gs, ort, lokal, data)
		return
	_folgen_offen = false
	var boss_vorher := bool(run.get("boss_defeated", false))
	_welt_uebernehmen(gs, data)
	_lauf_geaendert(gs, boss_vorher)


## Gast: Der Welt-Zustand hat sich geändert. Ist der Portal-Boss gerade gefallen
## und die Dungeon-Szene läuft schon, startet sie neu: Das Abschlussfenster mit
## dem Rückweg baut sie nur beim Start.
func _lauf_geaendert(gs: Node, boss_vorher: bool) -> void:
	run_updated.emit()
	if gs.im_portal() and not boss_vorher and bool(gs.current_run.get("boss_defeated", false)):
		_dungeon_neu_laden()


## Gast: Beute vom Boss heißt, er ist besiegt. Der Stand des Hosts kommt erst,
## wenn der sein Ergebnisfenster schließt; bis dahin sähe der Gast den Boss noch
## und verlöre beim Verlassen oder Abbruch die Portal-Prämie.
func _boss_beute_merken(gs: Node, gains: Dictionary) -> void:
	if not _im_host_dungeon() or gs.current_run.is_empty() \
			or int(gains.get("ort", -1)) != gs.ort_id_aktuell() \
			or int(gains.get("lokal", -1)) != int(gs.current_run.get("floor", 0)):
		return
	var boss_vorher := bool(gs.current_run.get("boss_defeated", false))
	gs.current_run["boss_defeated"] = true
	_lauf_geaendert(gs, boss_vorher)


## "opened" bleibt lokal (Truhen pro Spieler) — nur Gegner, Boss und
## verbrauchte Portale sind geteilter Welt-Zustand.
func _welt_uebernehmen(gs: Node, data: Dictionary) -> void:
	var run: Dictionary = gs.current_run
	run["defeated"] = _ganzzahlen(data.get("defeated"))
	# Ein besiegter Boss bleibt besiegt: Eine Antwort des Hosts von kurz vor dem
	# Sieg kann nach der Beute ankommen (_boss_beute_merken).
	run["boss_defeated"] = bool(run.get("boss_defeated", false)) or _wahr(data.get("boss_defeated"))
	if data.get("gegner_by_floor") is Dictionary:
		run["gegner_by_floor"] = _bestand_lesen(data["gegner_by_floor"])
	if not gs.im_portal():
		for event_id in _ganzzahlen(data.get("portale")):
			_portal_abhaken(gs, event_id)


## Gegner-Bestand je Ebene: {"ebene": [[id, x, y], …]} (GegnerNachschub).
static func _bestand_lesen(roh: Dictionary) -> Dictionary:
	var bestand := {}
	for ebene in roh:
		var liste: Array = []
		for eintrag in _liste(roh[ebene]):
			var werte := _ganzzahlen(eintrag)
			if werte.size() == 3:
				liste.append(werte)
		bestand[str(ebene)] = liste
	return bestand


## Gast: Steht der Held an einem neuen Ort, den Stand des Hosts holen. Ein
## run_update, das vor dem eigenen Ebenenwechsel ankam, wurde verworfen
## (_apply_run_state) und käme sonst nicht wieder.
func _stand_anfordern(ort: int) -> void:
	var gs := _game_state()
	if ort < 0 or gs == null or not gs.coop_guest_run or gs.current_run.is_empty():
		_stand_fuer = Vector2i(-1, -1)
		return
	var stelle := Vector2i(ort, int(gs.current_run.get("floor", 0)))
	if stelle == _stand_fuer:
		return
	_stand_fuer = stelle
	send_to_host("state_request", {})


## Gast: Der Host ist schon tiefer (er ging weiter, während der Gast noch in der
## Portal-Karte oder unterwegs war). Allein darf ein Gast die Treppe nicht
## nehmen, also kommt er hier nach. Nach oben geht es nie.
func _dem_host_folgen(gs: Node, ort: int, lokal: int, data: Dictionary) -> void:
	var ziel := -1
	if ort == gs.ort_id_aktuell():
		var karte: Variant = gs.current_run.get("card")
		if gs.im_portal() and karte is DungeonCard and lokal <= karte.portal_ebenen:
			ziel = lokal
	elif not gs.im_portal() and ort < PORTAL_ORT_BASIS:
		ziel = ort
	if ziel <= int(gs.current_run.get("floor", 0)):
		return
	_folgen_offen = false
	gs.ebene_wechseln(ziel)
	_welt_uebernehmen(gs, data)
	_ort_sofort_melden(gs)
	_dungeon_neu_laden()


## Läuft gerade die Dungeon-Szene, startet sie neu und liest GameState frisch.
## In anderen Szenen (Inventar, Kampfansicht) genügt der geänderte Lauf: Sie
## führen von selbst zurück in den Dungeon. Ohne laufende Szene ist schon ein
## Wechsel unterwegs.
func _dungeon_neu_laden() -> void:
	if not is_inside_tree():
		return
	var szene := get_tree().current_scene
	if szene == null or szene.scene_file_path != DUNGEON_SCENE:
		return
	var blende := get_node_or_null("/root/Blende")
	if blende != null:
		blende.neu_laden(blende.Art.ORT)


## Übernimmt eine Positionsmeldung. Beim Host kommt sie aus _gast_position
## (Name und Typen geprüft), beim Gast vom Host.
func _apply_pos(data: Dictionary) -> void:
	var who := _text(data.get("name"))
	var ort := _zahl(data.get("floor"), -1)
	if role == Role.GUEST and _wahr(data.get("host")):
		host_ort = ort if ort >= 0 else -1
		# Der Host meldet sich mit dem ersten Helden seiner Party; stellt er um,
		# bliebe unter dem alten Namen eine Figur stehen.
		if who != _host_meldename:
			remote_players.erase(_host_meldename)
			_host_meldename = who
	if who == "" or who == my_hero_name():
		return
	if ort < 0 and ort != ORT_STADT:
		remote_players.erase(who)
		return
	var vorher: Dictionary = remote_players.get(who, {})
	var aus: Dictionary = _ausruestung_lesen(data["aus"]) if data.get("aus") is Dictionary \
		else vorher.get("aus", {})
	var daten := data.duplicate()
	daten["aus"] = aus  # zum Weiterreichen an Nachzügler immer vollständig
	remote_players[who] = {
		"pos": Vector2(_komma(data.get("x")), _komma(data.get("y"))),
		"floor": ort,
		"tile": _zahl(data.get("tile"), -1),
		"blick": _komma(data.get("blick")),
		"aus": aus,
		"drin": _text(data.get("drin")),
		"daten": daten,
	}


## Host: Positionsmeldung eines Gasts annehmen und an alle ANDEREN Gäste
## weiterreichen (der Host ist die Drehscheibe). Der Name kommt vom Host, nicht
## aus der Meldung.
func _gast_position(peer_id: int, data: Dictionary) -> void:
	var info: Dictionary = _guests[peer_id]
	if info["hero"] == null:
		return
	var ort := _zahl(data.get("floor"), -1)
	if ort < 0 and ort != ORT_STADT:
		ort = -1
	var soll: Dictionary = info.get("soll_ort", {})
	if not soll.is_empty():
		var von := int(soll["von"])
		var alt := ort == von or (ort < 0 and von < 0)
		if alt and ort != int(soll["ort"]) and not _wahr(data.get("fest")) \
				and Time.get_ticks_msec() < int(soll["bis"]):
			return  # noch von vor dem Wechsel, den der Host schon eingetragen hat
		info.erase("soll_ort")
	var sauber := {"name": String(info["name"]), "floor": ort,
		"x": _komma(data.get("x")), "y": _komma(data.get("y")),
		"tile": _zahl(data.get("tile"), -1), "blick": _komma(data.get("blick")),
		"drin": _text(data.get("drin")).left(40)}
	if data.get("aus") is Dictionary:
		sauber["aus"] = _ausruestung_lesen(data["aus"])
	_apply_pos(sauber)
	for other_id in _guests:
		if other_id != peer_id and _guests[other_id]["hero"] != null:
			_send(_guests[other_id]["peer"], "pos", sauber)
	_ort_gemeldet(String(info["name"]), ort)


## Host: Ein Gast wechselt mit dem Host den Ort (Beitritt, Portal-Karte). Der
## neue Ort gilt sofort, damit der nächste Kampf und die nächste Abstimmung den
## Gast einschließen; Meldungen vom alten Ort, die noch unterwegs sind, zählen
## nicht (_gast_position).
func _ort_setzen(peer_id: int, ort: int) -> void:
	var info: Dictionary = _guests[peer_id]
	var wer := String(info["name"])
	var vorher: Dictionary = remote_players.get(wer, {})
	info["soll_ort"] = {"ort": ort, "von": int(vorher.get("floor", -1)),
		"bis": Time.get_ticks_msec() + ORT_FRIST_MS}
	var hero: Combatant = info["hero"]
	var daten: Dictionary = (vorher.get("daten", {}) as Dictionary).duplicate()
	daten.merge({"name": wer, "floor": ort, "drin": "",
		"tile": hero.portrait_tile if hero != null else -1}, true)
	_apply_pos(daten)
	_ort_gemeldet(wer, ort)


## Gast: den wahren Ort melden, auch gegen einen, den der Host schon eingetragen
## hat ("fest"): beim Verlassen und wenn ein Wechsel nicht zustande kam.
func _ort_fest_melden() -> void:
	var gs := _game_state()
	var ort := -1
	var pos := Vector2.ZERO
	if gs != null and gs.coop_guest_run:
		ort = gs.ort_id_aktuell()
		pos = gs.current_run.get("player_pos", Vector2.ZERO)
	# Session-Name (ggf. mit Beinamen) — sonst bliebe beim Host ein Phantom.
	send_to_host("pos", {"name": my_hero_name(), "floor": ort, "x": pos.x, "y": pos.y, "fest": true})


## Steht der Host an diesem Ort? Offline und beim Host selbst sinngemäß: Ein
## Gast darf Treppe und Portal nur mit ihm nehmen.
func host_am_ort(ort: int) -> bool:
	match role:
		Role.GUEST:
			return host_ort == ort
		Role.HOST:
			return _mein_ort == ort
	return true


## Gast: der gerade offene Dungeon des Hosts: {"host", "ebene" (Index der
## Haupt-Ebene ab 0), "in_portal"}, {} = keiner.
func offener_dungeon() -> Dictionary:
	return _offener_dungeon.duplicate()


## Dungeon-Präsenzen vergessen (Dungeon zu / verlassen) — wer in der Stadt
## steht, bleibt sichtbar.
func dungeon_praesenz_loeschen() -> void:
	for who in remote_players.keys():
		if int(remote_players[who]["floor"]) >= 0:
			remote_players.erase(who)


## Mitspieler an einem Ort (Ort-ID oder ORT_STADT).
func spieler_am_ort(ort: int) -> Array[String]:
	var namen: Array[String] = []
	for who in remote_players:
		if int(remote_players[who]["floor"]) == ort:
			namen.append(String(who))
	return namen


# --- Session beenden -----------------------------------------------------------

func stop() -> void:
	laufender_kampf = {}
	if role == Role.HOST:
		for peer_id in _guests:
			_remove_guest_hero(peer_id)
			_guests[peer_id]["peer"].peer_disconnect()
		_guests.clear()
		_refresh_roster()
	elif role == Role.GUEST and _server_peer != null:
		_server_peer.peer_disconnect()
	if _enet != null:
		# Disconnect-Kommandos brauchen ein paar Service-Runden, damit die
		# Gegenseite sie wirklich bekommt — flush() allein schickt sie nicht.
		for i in 8:
			_enet.service(10)
		_enet.destroy()
		_enet = null
	_server_peer = null
	_hello_sent = false
	if _upnp_mapped_port > 0:
		_remove_upnp(_upnp_mapped_port)
		_upnp_mapped_port = -1
	_sitzung_aufraeumen()
	if role != Role.OFFLINE:
		role = Role.OFFLINE
		session_ended.emit()


## Alles, was nur zur Session gehört, vergessen (stop und Verbindungsabbruch):
## Abstimmung, Mitspieler, Roster, offener Dungeon, Angebot und Beitritts-Knopf.
## Sonst blockierte eine alte Abstimmung nach dem Neuverbinden Treppe und
## Boss, und Phantom-Figuren blieben stehen (Prüfung 2026-11-09).
func _sitzung_aufraeumen() -> void:
	_portal_praemie_sichern()
	abstimmung = {}
	remote_players.clear()
	roster = []
	_offener_dungeon = {}
	coop_run_closed = false
	laufender_kampf = {}
	host_ort = -1
	_host_meldename = ""
	_willkommen = false
	_mein_ort = -99
	_portal_frist_ms = 0
	_beitritt_offen = false
	_folgen_offen = false
	_stand_fuer = Vector2i(-1, -1)
	_angebot_zuletzt = {}
	_portal_vergessen()
	_dismiss_offer()
	_dismiss_join_button()


func _exit_tree() -> void:
	stop()
	if _upnp_thread != null and _upnp_thread.is_started():
		_upnp_thread.wait_to_finish()


# --- Poll-Schleife ---------------------------------------------------------------

func _process(_delta: float) -> void:
	if _enet == null:
		return
	# Pro Frame mehrere Ereignisse abholen, aber nie endlos hängen.
	for i in 64:
		var event: Array = _enet.service(0)
		var kind := int(event[0])
		if kind == ENetConnection.EVENT_NONE:
			break
		if kind == ENetConnection.EVENT_ERROR:
			stop()
			return
		var peer: ENetPacketPeer = event[1]
		match kind:
			ENetConnection.EVENT_CONNECT:
				_on_connect(peer)
			ENetConnection.EVENT_DISCONNECT:
				_on_disconnect(peer)
				if _enet == null:
					return
			ENetConnection.EVENT_RECEIVE:
				_on_packet(peer, peer.get_packet())
				if _enet == null:
					return
				# Ein Paket hat die Szene gewechselt: Die alte ist noch mit den
				# Signalen verbunden und verstünde das nächste Paket falsch. Es
				# wartet bis zum nächsten Bild, dann steht die neue.
				if is_inside_tree() and get_tree().current_scene == null:
					break
	if role == Role.HOST:
		_kick_silent_peers()
	elif _portal_frist_ms > 0 and Time.get_ticks_msec() > _portal_frist_ms:
		_portal_frist_ms = 0
		_portal_fehlschlag_melden("host_schweigt")


func _on_connect(peer: ENetPacketPeer) -> void:
	if role == Role.HOST:
		var peer_id := _next_peer_id
		_next_peer_id += 1
		_guests[peer_id] = {"peer": peer, "name": "", "hero": null,
			"joined_ms": Time.get_ticks_msec()}
	elif role == Role.GUEST and not _hello_sent:
		_hello_sent = true
		_send(_server_peer, "hello", {
			"version": PROTOCOL_VERSION,
			"welt": welt_pruefsumme,
			"name": _my_hero_name,
			"hero": get_meta(&"pending_hero", {}),
		})
		remove_meta(&"pending_hero")


func _on_disconnect(peer: ENetPacketPeer) -> void:
	if role == Role.HOST:
		var peer_id := _peer_id_of(peer)
		if peer_id < 0:
			return
		var was_named: String = _guests[peer_id]["name"]
		_remove_guest_hero(peer_id)
		_guests.erase(peer_id)
		_refresh_roster()
		if was_named != "" and was_named in abstimmung.get("teilnehmer", []):
			_abstimmung_beenden(false, was_named)
		if was_named != "":
			# Sein Avatar verschwindet bei allen aus dem Dungeon.
			remote_players.erase(was_named)
			broadcast("pos", {"name": was_named, "floor": -1, "x": 0, "y": 0})
			guest_left.emit(was_named)
			_broadcast_roster()
	elif role == Role.GUEST:
		# Host weg (oder hat uns abgelehnt und getrennt) » Session zu Ende.
		var enet := _enet
		_enet = null  # stop() soll nicht doppelt trennen
		if enet != null:
			enet.destroy()
		_server_peer = null
		_hello_sent = false
		_sitzung_aufraeumen()
		# Ein laufender Gast-Run wird von der Szene beendet (koop_lauf_beenden).
		coop_run_closed = true
		role = Role.OFFLINE
		session_ended.emit()


func _on_packet(peer: ENetPacketPeer, bytes: PackedByteArray) -> void:
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if parsed == null or not (parsed is Dictionary):
		return
	var type := _text(parsed.get("t"))
	var data: Dictionary = parsed.get("d", {}) if parsed.get("d", {}) is Dictionary else {}
	if role == Role.HOST:
		_handle_host_message(peer, type, data)
	else:
		_handle_guest_message(type, data)


# --- Nachrichten: Host-Seite --------------------------------------------------

## Nachrichten, die Net an Dungeon- und Kampfszene weiterreicht, mit ihren
## Feldern (Beispielwert = Typ). Neue Arten hier eintragen: Unbekanntes von
## Gästen wird verworfen, Felder mit falschem Typ fallen weg.
const GAST_NACHRICHTEN := {
	"guest_contact": {"enemy": 0, "floor": 0},
	"guest_mimic": {"id": 0, "floor": 0},
	"cmd_ready": {},
	"cmd_swap": {},
	"cmd_pick": {"kind": "", "target": 0, "skill": 0, "item": ""},
	"cmd_vorschau": {"skill": 0},
}


func _handle_host_message(peer: ENetPacketPeer, type: String, data: Dictionary) -> void:
	var peer_id := _peer_id_of(peer)
	if peer_id < 0:
		return
	if type == "hello":
		_handle_hello(peer_id, peer, data)
		return
	if _guests[peer_id]["hero"] == null:
		return  # ohne Handschlag gilt nichts
	match type:
		"join_dungeon":
			_beitritt_beantworten(peer_id)
		"state_request":
			var gs := _game_state()
			if gs != null and not gs.current_run.is_empty():
				var stand := _run_state_data(gs)
				stand["antwort"] = true
				_send(peer, "run_update", stand)
			else:
				_send(peer, "dungeon_closed", {})
		"guest_event":
			_apply_guest_event(peer_id, data)
		"hero_sync":
			var neu := _held_lesen(data.get("hero"))
			if neu != null:
				(_guests[peer_id]["hero"] as Combatant).abgleichen(neu)
		"vote_request":
			_abstimmung_anfrage(peer_id, data)
		"vote_answer":
			if _zahl(data.get("id"), -1) == int(abstimmung.get("id", -2)):
				_stimme(String(_guests[peer_id]["name"]), _wahr(data.get("ja")))
		"pos":
			_gast_position(peer_id, data)
		_:
			if GAST_NACHRICHTEN.has(type):
				message_received.emit(peer_id, type, _felder_lesen(data, GAST_NACHRICHTEN[type]))


## Host: Ein Gast will in den Dungeon. In einer Portal-Karte geht das nicht:
## Er bekommt das Angebot mit diesem Vermerk zurück.
func _beitritt_beantworten(peer_id: int) -> void:
	var peer: ENetPacketPeer = _guests[peer_id]["peer"]
	var gs := _game_state()
	if gs == null or gs.current_run.is_empty():
		_send(peer, "dungeon_closed", {})
		return
	if gs.im_portal():
		var angebot := _angebot_daten(gs)
		angebot["still"] = true
		angebot["gesperrt"] = true
		_send(peer, "dungeon_opened", angebot)
		return
	_send(peer, "dungeon_state", _run_state_data(gs))
	_positionen_senden(peer_id)
	# Nach dem Zustand: Läuft hier eine Abstimmung, ist der Gast gleich dabei.
	_ort_setzen(peer_id, gs.ort_id_aktuell())


func _handle_hello(peer_id: int, peer: ENetPacketPeer, data: Dictionary) -> void:
	if _guests[peer_id]["hero"] != null:
		return  # schon dabei
	var version := _zahl(data.get("version"))
	if version != PROTOCOL_VERSION:
		_reject(peer, Loc.pick("Spielversionen passen nicht zusammen (Host: %d, Gast: %d).",
			"Game versions do not match (host: %d, guest: %d).") % [PROTOCOL_VERSION, version])
		return
	# Host und Gast bauen den Dungeon jeder für sich: Er muss derselbe sein.
	if _zahl(data.get("welt"), -1) != welt_pruefsumme:
		_reject(peer, Loc.pick("Dungeon-Version passt nicht.", "Dungeon version does not match."))
		return
	var gs := _game_state()
	if gs == null or gs.party.size() >= HeroLibrary.MAX_PARTY_SIZE:
		_reject(peer, Loc.pick("Die Party des Hosts hat keinen freien Platz.",
			"The host's party has no free slot."))
		return
	var hero := _held_lesen(data.get("hero"))
	if hero == null or hero.display_name == "":
		_reject(peer, Loc.pick("Held konnte nicht übertragen werden.",
			"Hero could not be transferred."))
		return
	# Freie Namen können kollidieren (Held des Hosts heißt genauso) —
	# der Gast bekommt für die Session einen Beinamen. Positionen, Roster
	# und Kampf-Meldungen laufen über diesen Session-Namen ("your_name").
	var base_name := hero.display_name
	if _name_in_use(hero.display_name):
		hero.display_name = base_name + Loc.pick(" (Gast)", " (guest)")
	if _name_in_use(hero.display_name):
		hero.display_name = "%s %d" % [base_name, peer_id]
	# Der Gast-Held belegt einen Party-Slot — markiert, damit er weder in
	# den Spielstand des Hosts wandert noch die Session überlebt.
	hero.set_meta(&"guest_peer", peer_id)
	gs.party.append(hero)
	_guests[peer_id]["name"] = hero.display_name
	_guests[peer_id]["hero"] = hero
	_refresh_roster()
	_send(peer, "welcome", {"host_name": _host_name(), "roster": roster,
		"your_name": hero.display_name})
	_broadcast_roster()
	# Läuft beim Host schon ein Dungeon, bekommt der Neuankömmling das
	# Beitritts-Angebot sofort.
	if not gs.current_run.is_empty():
		_send(peer, "dungeon_opened", _angebot_daten(gs))
	_positionen_senden(peer_id)
	guest_joined.emit(_guests[peer_id]["name"])


## Host: Wer gerade wo steht, an einen Gast (Handschlag, Beitritt). Wer still
## steht, meldet sonst nichts, und ein Gast vergisst beim Verlassen des Dungeons
## alle Positionen darin. Die eigene geht hier gleich mit, auch wenn keine Szene
## läuft, die sie melden würde (Inventar, Kampf).
func _positionen_senden(peer_id: int) -> void:
	var peer: ENetPacketPeer = _guests[peer_id]["peer"]
	for wer in remote_players:
		if wer != _guests[peer_id]["name"] and remote_players[wer].has("daten"):
			_send(peer, "pos", remote_players[wer]["daten"])
	# Zwischen zwei Ebenen steht in _mein_ort noch die alte: Im Dungeon zählt der Lauf.
	var gs := _game_state()
	var ort := _mein_ort
	if ort >= 0:
		ort = gs.ort_id_aktuell() if gs != null else -1
	if ort >= 0 or ort == ORT_STADT:
		_send(peer, "pos", {"name": my_hero_name(), "floor": ort, "x": _meine_pos.x, "y": _meine_pos.y,
			"tile": _my_portrait_tile(), "drin": _pos_last_drin, "aus": _meine_ausruestung(), "host": true})
	praesenz_erneuern()


func _reject(peer: ENetPacketPeer, reason: String) -> void:
	_send(peer, "reject", {"reason": reason})
	peer.peer_disconnect_later()


func _remove_guest_hero(peer_id: int) -> void:
	var hero: Combatant = _guests.get(peer_id, {}).get("hero")
	if hero == null:
		return
	var gs := _game_state()
	if gs != null:
		gs.party.erase(hero)
	_guests[peer_id]["hero"] = null


func _kick_silent_peers() -> void:
	var now := Time.get_ticks_msec()
	for peer_id in _guests.keys():
		var info: Dictionary = _guests[peer_id]
		if info["hero"] == null and now - int(info["joined_ms"]) > HELLO_TIMEOUT_MS:
			info["peer"].peer_disconnect()
			_guests.erase(peer_id)


func _host_name() -> String:
	var gs := _game_state()
	if gs != null:
		for member in gs.party:
			if not member.has_meta(&"guest_peer"):
				return member.display_name
	return "Host"


## Ist der Name in dieser Welt schon vergeben (Party ODER Bank)?
func _name_in_use(candidate: String) -> bool:
	var gs := _game_state()
	if gs == null:
		return false
	for member in gs.party + gs.reserve:
		if member.display_name == candidate:
			return true
	return false


# --- Nachrichten: Gast-Seite -----------------------------------------------------

func _handle_guest_message(type: String, data: Dictionary) -> void:
	match type:
		"welcome":
			if _willkommen:
				return  # nur einmal: Der Session-Name gilt bis zum Ende
			_willkommen = true
			roster = _roster_lesen(data.get("roster"))
			var mein_name := _text(data.get("your_name"))
			if mein_name != "":
				_net_name = mein_name
			roster_changed.emit()
			join_accepted.emit()
		"reject":
			join_rejected.emit(_text(data.get("reason"), "?"))
			# Der Host trennt gleich von sich aus (peer_disconnect_later).
		"roster":
			roster = _roster_lesen(data.get("list"))
			roster_changed.emit()
		"gains":
			_apply_gains(_gewinn_lesen(data))
		"item_used":
			# Der Host hat im Kampf ein Item aus dem Inventar meines Helden
			# eingesetzt (an seiner Kopie): hier beim Original abziehen. Hier und
			# nicht in der Kampfansicht — die Meldung zählt auch, wenn die gerade
			# geschlossen ist.
			var held := my_local_hero()
			if held != null and held.item_nehmen(StringName(_text(data.get("id")))) and autosave:
				_game_state().save_game()
		"dungeon_opened":
			_dungeon_angeboten(data)
		"dungeon_closed":
			_offener_dungeon = {}
			_beitritt_offen = false
			_portal_frist_ms = 0
			host_ort = -1
			_dismiss_offer()
			_dismiss_join_button()
			_portal_praemie_sichern()
			coop_run_closed = true
			abstimmung = {}
			dungeon_praesenz_loeschen()
			if not laufender_kampf.is_empty():
				# Der Lauf endete ohne Kampfende-Meldung: Die Kampfansicht wartet nicht weiter.
				laufender_kampf = {}
				coop_battle_ended.emit({"victory": false, "fled": true})
		"dungeon_state":
			_dismiss_offer()
			_dismiss_join_button()
			_apply_dungeon_state(data)
		"run_update":
			_apply_run_state(data)
		"portal_start":
			_portal_start(data)
		"portal_end":
			_portal_ende(data)
		"pos":
			_apply_pos(data)
		"battle_started":
			var kampf := {"host": _text(data.get("host"), "?"),
				"fighters": _texte(data.get("fighters")), "is_boss": _wahr(data.get("is_boss"))}
			if my_hero_name() in kampf["fighters"] and _im_host_dungeon():
				laufender_kampf = kampf
			coop_battle_started.emit(kampf)
		"battle_ended":
			laufender_kampf = {}
			coop_battle_ended.emit({"victory": _wahr(data.get("victory")), "fled": _wahr(data.get("fled"))})
		"cmd_phase":
			if _im_host_dungeon() and not laufender_kampf.is_empty():
				message_received.emit(0, type, data)
			else:
				# Der Kampf begann, während der Gast den Dungeon verließ (womöglich
				# ist er schon zurück, aber ohne Kampfansicht): Sein Held
				# verteidigt, sonst wartete der Host ohne Ende auf die Wahl.
				send_to_host("cmd_pick", {"kind": "defend"})
		"vote_open":
			abstimmung = _abstimmung_lesen(data)
			abstimmung_geaendert.emit(abstimmung)
		"vote_result":
			_abstimmung_ergebnis(data)
		_:
			message_received.emit(0, type, data)


## Gast: Steht der eigene Held im (noch offenen) Dungeon des Hosts?
func _im_host_dungeon() -> bool:
	var gs := _game_state()
	return gs != null and gs.coop_guest_run and not coop_run_closed


## Gast: Der Host hat einen Dungeon betreten ("still": nur Ebene oder
## Portal-Stand geändert; "gesperrt": Antwort auf einen Beitritt während einer
## Portal-Karte).
func _dungeon_angeboten(data: Dictionary) -> void:
	_offener_dungeon = {"host": _text(data.get("host"), "?"),
		"ebene": clampi(_zahl(data.get("ebene")), 0, PORTAL_ORT_BASIS - 1),
		"in_portal": _wahr(data.get("in_portal"))}
	var still := _wahr(data.get("still"))
	if _im_host_dungeon():
		# Ein neuer Lauf, während der Gast noch im alten steht: Der ist vorbei.
		if _zahl(data.get("run_seed")) == int(_game_state().current_run.get("run_seed", 0)):
			if still:
				return
		else:
			_portal_praemie_sichern()
			coop_run_closed = true
			dungeon_praesenz_loeschen()
	if _wahr(data.get("gesperrt")):
		_beitritt_offen = false
		_dismiss_join_button()
		_show_offer_ui()
	elif still:
		if _offer_layer != null:
			_show_offer_ui()
		else:
			_show_join_button()
	else:
		_dismiss_join_button()  # das Modal übernimmt
		dungeon_offered.emit(String(_offener_dungeon["host"]), int(_offener_dungeon["ebene"]))
		_show_offer_ui()


# --- Portal-Karten --------------------------------------------------------------
# Hinein geht es nur gemeinsam mit dem Host: Er führt die Abstimmung, würfelt
# die Karte, betritt sie und schickt sie den Teilnehmern ("portal_start"). Zurück
# geht jeder für sich (GameState.portal_verlassen). Dass der Host zurück ist,
# merkt Net beim nächsten notify_run_update und meldet es ("portal_end").

## Ein Portal-Ereignis benutzen. ort = Ort-ID, event_id = ID des Portals, wie sie
## in "events_used" steht (Ebenen-ID). Rückgabe PORTAL_*: Nur bei PORTAL_ALLEIN
## betritt der Aufrufer die Karte selbst.
func portal_anfragen(ort: int, event_id: int) -> int:
	if role == Role.OFFLINE:
		return PORTAL_ALLEIN
	if role == Role.GUEST:
		if host_ort != ort:
			return PORTAL_HOST_FEHLT
		if abstimmung.is_empty() and _portal_frist_ms <= 0:
			send_to_host("vote_request", {"art": "portal", "floor": ort, "event_id": event_id})
		return PORTAL_ABSTIMMUNG
	if not abstimmung.is_empty():
		return PORTAL_ABSTIMMUNG
	var teilnehmer := teilnehmer_fuer("portal", ort)
	if my_hero_name() not in teilnehmer:
		teilnehmer.append(my_hero_name())
	if teilnehmer.size() <= 1:
		return PORTAL_ALLEIN
	_abstimmung_eroeffnen("portal", ort, my_hero_name(), teilnehmer, event_id)
	return PORTAL_ABSTIMMUNG


## Host: Kann die Party dieses Portal jetzt betreten? Es muss auf der
## Haupt-Ebene stehen, auf der er ist, und darf nicht verbraucht sein.
func _portal_moeglich(ort: int, event_id: int) -> bool:
	var gs := _game_state()
	return gs != null and not gs.current_run.is_empty() and not gs.im_portal() \
		and gs.ort_id_aktuell() == ort and _ebene_von(event_id) == ort \
		and event_id not in _liste(gs.current_run.get("events_used"))


## Host: Alle sind bereit. Karte würfeln, betreten, Teilnehmer mitnehmen.
func _portal_beginnen(ende: Dictionary) -> void:
	var gs := _game_state()
	var ort := int(ende["floor"])
	var event_id := int(ende["event_id"])
	var karte := PortalKarte.fuer_portal(int(gs.current_run.get("run_seed", 0)), ort)
	_stelle_merken(gs)
	if not gs.portal_betreten(karte, event_id, ort):
		return  # geprüft in _portal_moeglich; die Gäste brechen nach ihrer Frist ab
	var portal_ort := PORTAL_ORT_BASIS + ort
	_portal_ort = portal_ort
	_portal_event = event_id
	_portal_erfolg = false
	var paket := {"ort": portal_ort, "ruecksprung": ort, "event_id": event_id,
		"karte": karte.to_dict(), "teilnehmer": ende["teilnehmer"]}
	for peer_id in _guests:
		if _guests[peer_id]["hero"] != null and String(_guests[peer_id]["name"]) in ende["teilnehmer"]:
			_send(_guests[peer_id]["peer"], "portal_start", paket)
			_ort_setzen(peer_id, portal_ort)
	_ort_sofort_melden(gs)
	_angebot_abgleichen(gs)
	portal_gestartet.emit(portal_ort)
	_dungeon_neu_laden()


## Host: Hat er seit der letzten Meldung eine Portal-Karte betreten (allein,
## oder ein geladener Lauf begann darin) oder verlassen?
func _portal_abgleichen(gs: Node) -> void:
	if gs.im_portal():
		_portal_ort = gs.ort_id_aktuell()
		_portal_event = int(gs.current_run["portal"].get("event_id", -1))
		_portal_erfolg = bool(gs.current_run.get("boss_defeated", false))
		return
	if _portal_ort < 0:
		return
	var ort := _portal_ort
	var erfolg := _portal_erfolg
	broadcast("portal_end", {"ort": ort, "event_id": _portal_event, "erfolg": erfolg})
	_portal_ort = -1
	_portal_event = -1
	_portal_erfolg = false
	# Ohne besiegten Boss kommen die Gäste sofort mit zurück (_portal_ende).
	if not erfolg:
		for peer_id in _guests:
			var wo: Dictionary = remote_players.get(String(_guests[peer_id]["name"]), {})
			if _guests[peer_id]["hero"] != null and int(wo.get("floor", -1)) == ort:
				_ort_setzen(peer_id, gs.ort_id_aktuell())
	portal_beendet.emit(ort)


## Host: Der Lauf ist neu oder vorbei.
func _portal_vergessen() -> void:
	_portal_ort = -1
	_portal_event = -1
	_portal_erfolg = false


## Gast: Die Portal-Karte des Hosts ist da. Passt sie nicht (falsche Daten,
## andere Ebene), bleibt der Gast, wo er ist, und meldet das dem Host.
func _portal_start(data: Dictionary) -> void:
	_portal_frist_ms = 0
	var gs := _game_state()
	if gs == null or my_hero_name() not in _liste(data.get("teilnehmer")):
		return
	var ort := _zahl(data.get("ort"), -1)
	var event_id := _zahl(data.get("event_id"), -1)
	var karte := _portal_karte_lesen(data.get("karte"))
	if _im_host_dungeon() and not gs.im_portal():
		_stelle_merken(gs)
	if not _im_host_dungeon() or gs.im_portal() or karte == null \
			or ort < PORTAL_ORT_BASIS or event_id < 0 \
			or _zahl(data.get("ruecksprung"), -1) != gs.haupt_ebene() \
			or not gs.portal_betreten(karte, event_id, ort - PORTAL_ORT_BASIS):
		_ort_fest_melden()
		_stand_fuer = Vector2i(-1, -1)  # neu fragen: Der Host geht womöglich ohne ihn weiter
		if _im_host_dungeon():
			_portal_fehlschlag_melden("karte")
		return
	abstimmung = {}
	host_ort = ort
	_ort_sofort_melden(gs)
	portal_gestartet.emit(ort)
	_dungeon_neu_laden()


## Gast: Aus dem Portal wird nichts. Die Dungeon-Szene zeigt das wie eine
## beendete Abstimmung.
func _portal_fehlschlag_melden(grund: String) -> void:
	var gs := _game_state()
	abstimmung_beendet.emit({"id": -1, "art": "portal", "event_id": -1, "von": my_hero_name(),
		"floor": gs.ort_id_aktuell() if gs != null else -1,
		"teilnehmer": [my_hero_name()], "ja": [], "ok": false, "nein": "", "grund": grund})


## Gast: Der Host ist zurück im Haupt-Dungeon. Ist der Boss besiegt, bleibt dem
## Gast sein Abschlussfenster, und er geht selbst. Sonst holt Net ihn zurück:
## Ohne den Host gibt es dort keine Kämpfe.
func _portal_ende(data: Dictionary) -> void:
	var gs := _game_state()
	if gs == null or not _im_host_dungeon():
		return
	var ort := _zahl(data.get("ort"), -1)
	var geholt := false
	if gs.im_portal():
		if gs.ort_id_aktuell() == ort and not bool(gs.current_run.get("boss_defeated", false)):
			gs.portal_verlassen(_wahr(data.get("erfolg")))
			laufender_kampf = {}
			_ort_sofort_melden(gs)
			geholt = true
	else:
		_portal_abhaken(gs, _zahl(data.get("event_id"), -1))
	portal_beendet.emit(ort)
	if geholt:
		_dungeon_neu_laden()


## Gast: ein Portal der eigenen Haupt-Ebene als benutzt eintragen.
func _portal_abhaken(gs: Node, event_id: int) -> void:
	if _ebene_von(event_id) != int(gs.current_run.get("floor", 0)):
		return
	if not gs.current_run.get("events_used") is Array:
		gs.current_run["events_used"] = []
	if event_id not in gs.current_run["events_used"]:
		gs.current_run["events_used"].append(event_id)


## Haupt-Ebene einer Ebenen-ID (Ebene * EBENEN_ID_FAKTOR + Nummer), -1 bei
## ungültiger ID.
static func _ebene_von(event_id: int) -> int:
	@warning_ignore("integer_division")
	return event_id / EBENEN_ID_FAKTOR if event_id >= 0 else -1


## Vor einer Portal-Karte: Die Stelle am Portal kommt in den Haupt-Lauf.
func _stelle_merken(gs: Node) -> void:
	if _mein_ort == gs.ort_id_aktuell():
		gs.current_run["player_pos"] = _meine_pos


## Net hat den Lauf an einen anderen Ort gebracht: sofort melden, auch wenn
## gerade keine Dungeon-Szene läuft (Inventar), die es sonst täte.
func _ort_sofort_melden(gs: Node) -> void:
	praesenz_erneuern()
	update_presence(Vector2.ZERO, gs.ort_id_aktuell())


## Gast: Der Lauf des Hosts endet, während im Portal noch das Abschlussfenster
## steht: Die Prämie für den besiegten Boss gibt es trotzdem.
func _portal_praemie_sichern() -> void:
	var gs := _game_state()
	if gs == null or not gs.coop_guest_run or not gs.im_portal() \
			or not bool(gs.current_run.get("boss_defeated", false)):
		return
	gs.portal_verlassen(true)
	if autosave:
		gs.save_game()


# --- Bereit-Abstimmung (Treppe, Boss, Portal, Verlassen) ----------------------------
# Betrifft eine Aktion mehrere Spieler, entscheiden alle gemeinsam: Treppe, Boss
# und Portal die Spieler am selben Ort, Verlassen alle im Dungeon. Ein Nein
# beendet die Abstimmung. Wer allein ist, handelt sofort. Wer den Ort verlässt,
# fällt heraus; wer dazukommt, stimmt mit.

const ABSTIMMUNGS_ARTEN := ["treppe", "boss", "verlassen", "portal", "portal_zurueck"]
## Ohne den Host am Ort geht das nicht: Er rechnet die Kämpfe.
const NUR_MIT_HOST := ["treppe", "boss", "portal"]


## Heldennamen der Spieler an einem Ort (Ort-ID, eigener eingeschlossen).
func spieler_auf_ebene(floor_index: int) -> Array:
	var out: Array = []
	if _mein_ort == floor_index:
		out.append(my_hero_name())
	for name in remote_players:
		if int(remote_players[name].get("floor", -99)) == floor_index and name not in out:
			out.append(name)
	return out


## Alle Spieler, die gerade im Dungeon sind (Haupt-Ebene oder Portal-Karte).
func spieler_im_dungeon() -> Array:
	var out: Array = []
	if _mein_ort >= 0:
		out.append(my_hero_name())
	for name in remote_players:
		if int(remote_players[name].get("floor", -99)) >= 0 and name not in out:
			out.append(name)
	return out


func teilnehmer_fuer(art: String, floor_index: int) -> Array:
	return spieler_im_dungeon() if art == "verlassen" else spieler_auf_ebene(floor_index)


## Abstimmung anstoßen — false = niemand sonst betroffen, sofort handeln (nie bei
## einem Gast: Er fragt immer den Host, der allein weiß, wer wo steht; das
## Ergebnis kommt mit abstimmung_beendet). floor_index = Ort-ID. Portale
## betreten: portal_anfragen.
func abstimmung_starten(art: String, floor_index: int) -> bool:
	if role == Role.OFFLINE:
		return false
	if not abstimmung.is_empty():
		return true  # es läuft schon eine
	if role == Role.GUEST:
		send_to_host("vote_request", {"art": art, "floor": floor_index})
		return true
	var teilnehmer := teilnehmer_fuer(art, floor_index)
	if my_hero_name() not in teilnehmer:
		teilnehmer.append(my_hero_name())
	if teilnehmer.size() <= 1:
		return false
	_abstimmung_eroeffnen(art, floor_index, my_hero_name(), teilnehmer)
	return true


func abstimmung_antworten(ja: bool) -> void:
	if abstimmung.is_empty():
		return
	if role == Role.GUEST:
		send_to_host("vote_answer", {"id": int(abstimmung.get("id", -1)), "ja": ja})
	else:
		_stimme(my_hero_name(), ja)


func _abstimmung_anfrage(peer_id: int, data: Dictionary) -> void:
	if not abstimmung.is_empty() or not _guests.has(peer_id):
		return
	var von := String(_guests[peer_id]["name"])
	var art := _text(data.get("art"))
	if art not in ABSTIMMUNGS_ARTEN:
		return
	var floor_index := _zahl(data.get("floor"), -1)
	var event_id := _zahl(data.get("event_id"), -1)
	var antwort := {"id": -1, "art": art, "floor": floor_index, "event_id": event_id, "von": von,
		"teilnehmer": [von], "ja": [von], "ok": false, "nein": "", "grund": ""}
	if art in NUR_MIT_HOST and _mein_ort != floor_index:
		antwort["grund"] = "host_fehlt"
	elif art == "portal" and not _portal_moeglich(floor_index, event_id):
		antwort["grund"] = "portal_weg"
	if antwort["grund"] != "":
		_send(_guests[peer_id]["peer"], "vote_result", antwort)
		return
	var teilnehmer := teilnehmer_fuer(art, floor_index)
	if von not in teilnehmer:
		teilnehmer.append(von)
	if teilnehmer.size() <= 1:
		antwort["ok"] = true
		_send(_guests[peer_id]["peer"], "vote_result", antwort)
		return
	_abstimmung_eroeffnen(art, floor_index, von, teilnehmer, event_id)


func _abstimmung_eroeffnen(art: String, floor_index: int, von: String, teilnehmer: Array,
		event_id := -1) -> void:
	abstimmung = {"id": _abstimmung_naechste, "art": art, "floor": floor_index, "von": von,
		"teilnehmer": teilnehmer, "ja": [von], "event_id": event_id}
	_abstimmung_naechste += 1
	_abstimmung_senden("vote_open", abstimmung)
	abstimmung_geaendert.emit(abstimmung)


func _abstimmung_senden(type: String, daten: Dictionary) -> void:
	for peer_id in _guests:
		if _guests[peer_id]["hero"] != null \
				and String(_guests[peer_id]["name"]) in daten.get("teilnehmer", []):
			_send(_guests[peer_id]["peer"], type, daten)


func _stimme(name: String, ja: bool) -> void:
	if abstimmung.is_empty() or name not in abstimmung["teilnehmer"]:
		return
	if not ja:
		_abstimmung_beenden(false, name)
		return
	if name not in abstimmung["ja"]:
		abstimmung["ja"].append(name)
	_abstimmung_pruefen()


## Host: Sind alle bereit, ist sie durch, sonst sehen alle den neuen Stand.
func _abstimmung_pruefen() -> void:
	if abstimmung["ja"].size() >= abstimmung["teilnehmer"].size():
		_abstimmung_beenden(true, "")
	else:
		_abstimmung_senden("vote_open", abstimmung)
		abstimmung_geaendert.emit(abstimmung)


## Host: Ein Spieler steht jetzt an diesem Ort. Verlässt er den der laufenden
## Abstimmung, nimmt er nicht mehr teil (sonst bliebe sie offen); kommt er dazu,
## stimmt er mit.
func _ort_gemeldet(name: String, ort: int) -> void:
	if abstimmung.is_empty():
		return
	var betroffen: bool = ort >= 0 if abstimmung["art"] == "verlassen" else ort == int(abstimmung["floor"])
	var dabei: bool = name in abstimmung["teilnehmer"]
	if betroffen == dabei:
		return
	if betroffen:
		abstimmung["teilnehmer"].append(name)
		_abstimmung_pruefen()
		return
	abstimmung["teilnehmer"].erase(name)
	abstimmung["ja"].erase(name)
	# Seine Tafel verschwindet; ohne Namen in der Liste zeigt er keine Meldung.
	for peer_id in _guests:
		if String(_guests[peer_id]["name"]) == name:
			var ende := abstimmung.duplicate(true)
			ende.merge({"teilnehmer": [], "ok": false, "nein": "", "grund": "ort_verlassen"}, true)
			_send(_guests[peer_id]["peer"], "vote_result", ende)
	if name == String(abstimmung["von"]) or abstimmung["teilnehmer"].is_empty() \
			or (name == my_hero_name() and abstimmung["art"] in NUR_MIT_HOST):
		_abstimmung_beenden(false, "")
	else:
		_abstimmung_pruefen()


func _abstimmung_beenden(ok: bool, nein_von: String) -> void:
	var ende := abstimmung.duplicate(true)
	var portal: bool = ok and ende["art"] == "portal"
	ende["grund"] = ""
	if portal and not _portal_moeglich(int(ende["floor"]), int(ende["event_id"])):
		portal = false
		ok = false
		ende["grund"] = "portal_weg"
	elif ok and _im_kampf():
		# Der Letzte ohne Antwort ging, während der Host kämpft: Der Kampf
		# schreibt sein Ergebnis noch in diese Ebene.
		portal = false
		ok = false
		ende["grund"] = "kampf"
	ende["ok"] = ok
	ende["nein"] = nein_von
	_abstimmung_senden("vote_result", ende)
	abstimmung = {}
	var verpasst := abstimmung_beendet.get_connections().is_empty()
	abstimmung_beendet.emit(ende)
	if portal:
		_portal_beginnen(ende)
	elif ok and verpasst:
		_ergebnis_nachholen(ende)


## Host: Läuft gerade die Kampfszene?
func _im_kampf() -> bool:
	if not is_inside_tree():
		return false
	var szene := get_tree().current_scene
	return szene != null and szene.scene_file_path == BATTLE_SCENE


## Gast: Ergebnis der Abstimmung. Beim Portal handelt er erst, wenn die Karte des
## Hosts kommt ("portal_start").
func _abstimmung_ergebnis(data: Dictionary) -> void:
	abstimmung = {}
	var ende := _abstimmung_lesen(data)
	ende["ok"] = _wahr(data.get("ok"))
	ende["nein"] = _text(data.get("nein"))
	ende["grund"] = _text(data.get("grund"))
	var dabei: bool = ende["ok"] and my_hero_name() in ende["teilnehmer"]
	if dabei and ende["art"] == "portal":
		_portal_frist_ms = Time.get_ticks_msec() + PORTAL_FRIST_MS
	var verpasst := abstimmung_beendet.get_connections().is_empty()
	abstimmung_beendet.emit(ende)
	if dabei and verpasst:
		_ergebnis_nachholen(ende)


## Alle waren bereit, aber hier hört gerade keine Dungeon-Szene zu (der Spieler
## hat zugestimmt und dann das Inventar geöffnet): Der Lauf wechselt trotzdem mit
## den anderen den Ort, sonst bliebe er allein zurück.
func _ergebnis_nachholen(ende: Dictionary) -> void:
	var gs := _game_state()
	if gs == null or gs.current_run.is_empty() or gs.ort_id_aktuell() != int(ende["floor"]) \
			or (role == Role.GUEST and not _im_host_dungeon()):
		return
	match String(ende["art"]):
		"treppe":
			var karte: Variant = gs.current_run.get("card")
			var ebene := int(gs.current_run.get("floor", 0)) + 1
			if not gs.im_portal() or (karte is DungeonCard and ebene <= karte.portal_ebenen):
				gs.ebene_wechseln(ebene)
				_ort_sofort_melden(gs)
		"portal_zurueck":
			gs.portal_verlassen(bool(gs.current_run.get("boss_defeated", false)))
			_ort_sofort_melden(gs)


static func _abstimmung_lesen(data: Dictionary) -> Dictionary:
	return {"id": _zahl(data.get("id"), -1), "art": _text(data.get("art")),
		"floor": _zahl(data.get("floor"), -1), "event_id": _zahl(data.get("event_id"), -1),
		"von": _text(data.get("von"), "?"), "teilnehmer": _texte(data.get("teilnehmer")),
		"ja": _texte(data.get("ja"))}


## Host: Ein Gast hat einen Schrein oder Opferstein benutzt (Events sind pro
## Spieler, DQ9-Grotten) — die Wirkung trifft seinen Helden, dessen Werte der
## Host hält. Kraft/Schutz segnen den nächsten Kampf.
func _apply_guest_event(peer_id: int, data: Dictionary) -> void:
	var hero := guest_hero(peer_id)
	var gs := _game_state()
	if hero == null or gs == null or not hero.is_alive():
		return
	match _text(data.get("art")):
		"heilung":
			hero.heal(roundi(hero.max_hp * DungeonGenerator.SCHREIN_HEIL_ANTEIL))
		"mana":
			hero.mp = mini(hero.max_mp, hero.mp + roundi(hero.max_mp * DungeonGenerator.SCHREIN_MANA_ANTEIL))
		"opfer":
			hero.hp = maxi(1, hero.hp - roundi(hero.max_hp * DungeonGenerator.OPFER_ANTEIL))
		"kraft":
			if not gs.current_run.is_empty():
				gs.current_run["blessing"] = &"segen_kraft"
		"schutz":
			if not gs.current_run.is_empty():
				gs.current_run["blessing"] = &"segen_schutz"


## DQ9-Regel: Der Gast nimmt XP/Gold/Items/Materialien mit nach Hause —
## direkt in den EIGENEN Spielstand. Hat er einen Boss des Haupt-Dungeons
## mitbesiegt, wächst auch sein Einstieg (höchstens um einen Abschnitt), und er
## bekommt die Wahl des Bosses, über den er gewachsen ist (boss_wahlen). Liegt ein
## besiegter großer Boss dann in Reichweite, zählt sein Erstsieg (gains["erstsieg"]).
func _apply_gains(gains: Dictionary) -> void:
	var gs := _game_state()
	if gs == null:
		return
	gains.erase("erstsieg")  # setzt nur der Gast selbst
	var xp := int(gains.get("xp", 0))
	var level_im_kampf: int = gs.eigenes_party_level()  # vor den Sieg-XP
	if xp > 0:
		for member in gs.party:
			if member.display_name == _my_hero_name:
				# Fürs Beute-Panel der Kampfansicht: Level-Ups mitliefern.
				gains["levels_gained"] = member.gain_xp(xp)
				gains["hero_level"] = member.level
				break
	# Lauf-Bilanz und Chronik im eigenen Spielstand mitzählen.
	gs.bilanz_add("xp", xp)
	gs.bilanz_add("level_auf", int(gains.get("levels_gained", 0)))
	if gains.get("kampf", false):
		gs.bilanz_add("kaempfe")
		gs.chronik_add("kaempfe")
	if gains.get("boss", false):
		gs.chronik_add("bosse")
		_boss_beute_merken(gs, gains)
		if gains.has("boss_ebene") and not _wahr(gains.get("portal")):
			var einstieg_vorher := int(gs.tiefste_ebene)
			gs.tiefste_ebene_gutschreiben(_zahl(gains["boss_ebene"], -1))
			gs.boss_wahl_als_gast(_zahl(gains["boss_ebene"], -1), einstieg_vorher)
			if int(gs.tiefste_ebene) > einstieg_vorher:
				gains["neuer_einstieg"] = int(gs.tiefste_ebene) + 1  # Anzeige, ab 1
			# Großer Boss mit Namen: eigener Erstsieg, Belohnung schon gutgeschrieben.
			var erstsieg: Dictionary = gs.erstsieg_als_gast(_zahl(gains["boss_ebene"], -1), level_im_kampf)
			if not erstsieg.is_empty():
				gains["erstsieg"] = erstsieg
	gs.gold += int(gains.get("gold", 0))
	gs.bilanz_add("gold", int(gains.get("gold", 0)))
	var mats: Dictionary = gains.get("materials", {})
	for id_str in mats:
		gs.add_material(StringName(id_str), int(mats[id_str]))
		gs.bilanz_add("materialien", int(mats[id_str]))
	var funde: Array[ItemInstance] = []
	for item_data in _liste(gains.get("items")):
		var item := ItemInstance.from_dict(item_data)
		if item != null:
			funde.append(item)
	# Kampfbeute deckelt jeder selbst, mit seinem eigenen Auto-Verkauf-Filter.
	if gains.has("deckel"):
		var gedeckelt: Dictionary = gs.beute_deckeln(funde, int(gains["deckel"]))
		funde = gedeckelt["items"]
		var rest_gold := int(gedeckelt["gold"])
		gs.gold += rest_gold
		gs.bilanz_add("gold", rest_gold)
		gains["gold"] = int(gains.get("gold", 0)) + rest_gold
		gains["ueberschuss"] = int(gedeckelt["anzahl"])
		gains["ueberschuss_gold"] = rest_gold
	# Fürs Beute-Panel: die behaltenen Teile und je Teil seine Marken; was der
	# Auto-Verkauf nimmt, nur als Anzahl und Gold (wie beim Host).
	var gezeigt: Array = []
	var marken: Array = []
	var verkauft_anzahl := 0
	var verkauft_gold := 0
	for item in funde:
		gs.bilanz_item(item.rarity)
		var weg: int = gs.beute_aufnehmen(item)
		if weg == BEUTE_VERKAUFT:
			verkauft_anzahl += 1
			verkauft_gold += LootGenerator.sell_price(item)
			continue
		if weg == BEUTE_WARTET:
			# Taschen voll: wartet (Fenster zeigt der eigene Dungeon, nur lokal).
			gains["items_wartend"] = int(gains.get("items_wartend", 0)) + 1
		gezeigt.append(item.to_dict())
		marken.append(BeuteMarken.marken(item, gs.eigene_helden()))
	gains["items"] = gezeigt
	gains["marken"] = marken
	gains["verkauft_anzahl"] = verkauft_anzahl
	gains["verkauft_gold"] = verkauft_gold
	if int(gains.get("medaillen", 0)) > 0:
		gs.medaille(int(gains["medaillen"]))
	if autosave:
		gs.save_game()
	gains_received.emit(gains)


# --- Helfer ---------------------------------------------------------------------

func _send(peer: ENetPacketPeer, type: String, data: Dictionary) -> void:
	var bytes := JSON.stringify({"t": type, "d": data}).to_utf8_buffer()
	peer.send(0, bytes, ENetPacketPeer.FLAG_RELIABLE)


# Fremde Eingabe lesen: falscher Typ » Ersatzwert, nie ein Skriptfehler.

## Zahl, die sicher in einen int passt (kein NaN, kein Unendlich).
static func _ist_zahl(wert: Variant) -> bool:
	return wert is int or (wert is float and absf(wert) < 9.0e18)


static func _zahl(wert: Variant, ersatz := 0) -> int:
	return int(wert) if _ist_zahl(wert) else ersatz


static func _komma(wert: Variant) -> float:
	return clampf(float(wert), -1.0e6, 1.0e6) if _ist_zahl(wert) else 0.0


static func _wahr(wert: Variant) -> bool:
	return wert is bool and wert


static func _text(wert: Variant, ersatz := "") -> String:
	return String(wert) if wert is String or wert is StringName else ersatz


static func _liste(wert: Variant) -> Array:
	return wert if wert is Array else []


static func _ganzzahlen(wert: Variant) -> Array:
	var out: Array = []
	for eintrag in _liste(wert):
		if _ist_zahl(eintrag):
			out.append(int(eintrag))
	return out


static func _texte(wert: Variant) -> Array:
	var out: Array = []
	for eintrag in _liste(wert):
		if eintrag is String:
			out.append(eintrag)
	return out


## Passt ein Wert zu einer Form? Beispielwerte stehen für ihren Typ: 0 = Zahl,
## "" = Text, false = Ja/Nein, [Form] = Liste davon ([] = beliebig), {Feld: Form}
## = Dictionary, in dem vorhandene Felder passen müssen ("*" = alle Felder).
static func _form_passt(wert: Variant, form: Variant) -> bool:
	match typeof(form):
		TYPE_INT:
			return _ist_zahl(wert)
		TYPE_STRING:
			return wert is String
		TYPE_BOOL:
			return wert is bool
		TYPE_ARRAY:
			if not wert is Array:
				return false
			if not (form as Array).is_empty():
				for eintrag in wert:
					if not _form_passt(eintrag, form[0]):
						return false
			return true
		TYPE_DICTIONARY:
			if not wert is Dictionary:
				return false
			for feld in wert:
				if form.has("*") and not _form_passt(wert[feld], form["*"]):
					return false
				if form.has(feld) and not _form_passt(wert[feld], form[feld]):
					return false
			return true
	return false


## Nur die Felder der Form, mit passendem Typ; Zahlen als int.
static func _felder_lesen(data: Dictionary, form: Dictionary) -> Dictionary:
	var out := {}
	for feld in form:
		if data.has(feld) and _form_passt(data[feld], form[feld]):
			out[feld] = int(data[feld]) if form[feld] is int else data[feld]
	return out


const TEIL_FORM := {"base_id": "", "affix_ids": [""], "affix_rolls": [0], "rarity": 0, "item_level": 0}
const SKILL_FORM := {"name": "", "name_key": "", "block_ids": [""]}
const PLATZ_FORM := {"slot": 0, "item": TEIL_FORM}
const HELD_FORM := {"name": "", "portrait_tile": 0, "stats": {"*": 0}, "level": 0, "xp": 0,
	"stat_points": 0, "skill_points": 0, "meisterschaft": "", "weapon_invest": {"*": 0},
	"rebirths": 0, "peak_level": 0, "weapon_set_b": [PLATZ_FORM], "active_weapon_set": 0,
	"hp": 0, "mp": 0, "armor": 0, "magic_resist": 0, "equipment": [PLATZ_FORM],
	"skills": [SKILL_FORM], "rezeptbuch": [SKILL_FORM], "items": [""], "gepackt": [""], "leiden": []}
const HELD_LEVEL_MAX := 9999  ## Schranke gegen Unsinn, kein Spielwert
const HELD_NAME_MAX := 40


## Held eines Gasts aus dem Netz, null bei unbrauchbaren Daten.
static func _held_lesen(daten: Variant) -> Combatant:
	if not _form_passt(daten, HELD_FORM):
		return null
	var stufe := _zahl(daten.get("level"), 1)
	if stufe < 1 or stufe > HELD_LEVEL_MAX:
		return null
	for liste in ["equipment", "weapon_set_b"]:
		for eintrag: Dictionary in daten.get(liste, []):
			if _zahl(eintrag.get("slot"), -1) not in Enums.EquipSlot.values() \
					or _zahl((eintrag.get("item", {}) as Dictionary).get("rarity")) not in Enums.Rarity.values():
				return null
	var held := Combatant.from_dict(daten)
	if held != null:
		held.display_name = held.display_name.left(HELD_NAME_MAX)
	return held


## Beute-Paket vom Host: nur bekannte Felder (award_guest), Zahlen ab 0, nur
## lesbare Teile.
static func _gewinn_lesen(daten: Dictionary) -> Dictionary:
	var gewinn := _felder_lesen(daten, {"xp": 0, "gold": 0, "materials": {"*": 0}, "medaillen": 0,
		"kampf": false, "boss": false, "boss_ebene": 0, "portal": false, "ort": 0, "lokal": 0, "deckel": 0,
		"blitz": 0, "blitz_runde": 0})
	for feld in gewinn:
		if gewinn[feld] is int:
			gewinn[feld] = maxi(0, gewinn[feld])
	var teile: Array = []
	for teil in _liste(daten.get("items")):
		if _form_passt(teil, TEIL_FORM) and _zahl(teil.get("rarity")) in Enums.Rarity.values():
			teile.append(teil)
	gewinn["items"] = teile
	return gewinn


## Portal-Karte vom Host, null bei unbrauchbaren Daten. Beide Seiten bauen
## daraus dieselben Ebenen; jeder Wert muss in dem Bereich liegen, den
## PortalKarte.erzeugen liefert.
static func _portal_karte_lesen(daten: Variant) -> DungeonCard:
	if not _form_passt(daten, {"display_name": "", "name_teile": [0], "seed": 0, "tier": 0, "biome": 0,
			"portal_ebenen": 0, "modifier_ids": [""], "card_affix_ids": [""], "times_completed": 0,
			"legendary": false, "card_rarity": 0, "sonderregel": "", "sonder_element": 0,
			"sonderregel_2": "", "grundriss_version": 0}):
		return null
	var karten_seed := _zahl(daten.get("seed"), -1)
	var stufe := _zahl(daten.get("tier"))
	var ebenen := _zahl(daten.get("portal_ebenen"))
	var element := _zahl(daten.get("sonder_element"), -1)
	if karten_seed < 0 or karten_seed > 0xFFFFFFFF or stufe < 1 or stufe > HELD_LEVEL_MAX \
			or ebenen < PortalKarte.EBENEN_MIN or ebenen > PortalKarte.EBENEN_MAX \
			or _zahl(daten.get("biome"), -1) not in Enums.Biome.values() \
			or _zahl(daten.get("card_rarity")) not in Enums.Rarity.values() \
			or (element != -1 and element not in Enums.Element.values()):
		return null
	for feld in ["sonderregel", "sonderregel_2"]:
		var regel := _text(daten.get(feld))
		if regel != "" and StringName(regel) not in Sonderregeln.ALLE:
			return null
	var karte := DungeonCard.from_dict(daten)
	karte.legendary = false
	karte.times_completed = 0
	return karte


## Sichtbare Ausrüstung (FigurenBau.ausruestung_von): bekannte Felder mit
## passendem Typ.
static func _ausruestung_lesen(roh: Dictionary) -> Dictionary:
	var aus := _felder_lesen(roh, {"bekannt": false, "waffe": "", "neben": "", "helm": "",
		"handschuhe": "", "stiefel": "", "element": "", "ruestung": 0, "haar": 0, "look": {"*": 0}})
	if aus.has("haar"):
		aus["haar"] = posmod(aus["haar"], 15)
	return aus


static func _roster_lesen(wert: Variant) -> Array:
	var out: Array = []
	for eintrag in _liste(wert):
		if eintrag is Dictionary:
			out.append({"name": _text(eintrag.get("name"), "?"), "level": _zahl(eintrag.get("level"), 1),
				"guest": _wahr(eintrag.get("guest"))})
	return out


func _peer_id_of(peer: ENetPacketPeer) -> int:
	for peer_id in _guests:
		if _guests[peer_id]["peer"] == peer:
			return peer_id
	return -1


func _refresh_roster() -> void:
	roster = []
	var gs := _game_state()
	if gs == null:
		return
	for member in gs.party:
		roster.append({"name": member.display_name, "level": member.level,
			"guest": member.has_meta(&"guest_peer")})
	roster_changed.emit()


func _broadcast_roster() -> void:
	broadcast("roster", {"list": roster})


# --- „Dungeon von X“: Beitrittsangebot über jeder Szene --------------------------

func _show_offer_ui() -> void:
	# Wer schon im Dungeon des Hosts steht, braucht kein neues Angebot.
	if not is_inside_tree() or _offener_dungeon.is_empty() or _im_host_dungeon():
		return
	var host_name := String(_offener_dungeon["host"])
	var ebene := int(_offener_dungeon["ebene"])
	var gesperrt := bool(_offener_dungeon["in_portal"])
	_dismiss_offer()
	_offer_layer = CanvasLayer.new()
	_offer_layer.layer = 90
	add_child(_offer_layer)
	# Merksatz: Anker + Offsets VOR dem Einhängen setzen — sonst steht das
	# Overlay mit Größe 0 oben links statt in der Bildmitte.
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_offer_layer.add_child(dim)
	var root := CenterContainer.new()
	root.theme = UiTheme.get_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_offer_layer.add_child(root)
	Bewegung.ebene_auf(_offer_layer)
	var panel := PanelContainer.new()
	root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var label := Label.new()
	label.text = Loc.pick("Dungeon von %s\nEbene %d  ·  Gegnerstufe %d", "%s's dungeon\nFloor %d  ·  enemy level %d") \
		% [host_name, ebene + 1, HauptDungeon.stufe(ebene)]
	var held := my_local_hero()
	if held != null:
		label.text += "\n" + Loc.pick("%s: Level %d", "%s: level %d") % [held.display_name, held.level]
	if gesperrt:
		label.text += "\n" + Loc.pick("Der Host ist in einer Portal-Karte. Der Beitritt ist nach der Rückkehr möglich.",
			"The host is in a portal map. Joining is possible after the return.")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	var join := Button.new()
	join.text = Loc.pick("Beitreten", "Join")
	join.custom_minimum_size = Vector2(120, 40)
	join.disabled = gesperrt
	join.pressed.connect(func() -> void:
		_dismiss_offer()
		request_dungeon_join())
	buttons.add_child(join)
	var later := Button.new()
	later.text = Loc.pick("Später", "Later")
	later.custom_minimum_size = Vector2(120, 40)
	later.pressed.connect(func() -> void:
		# Weggeklickt ≠ vertan: der Dauer-Knopf unten rechts bleibt,
		# solange der Dungeon des Hosts offen ist.
		_dismiss_offer()
		_show_join_button())
	buttons.add_child(later)
	# Tastatur bleibt im Angebot, solange es über der Szene liegt.
	_offer_freigeben = UiTheme.fokus_einsperren(root)
	(later if gesperrt else join).grab_focus.call_deferred()
	# Sfx über den Baum holen — als Identifier würde net.gd im Headless-
	# Selbsttest (ohne Autoloads) nicht kompilieren.
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx != null:
		sfx.play(&"bestaetigen")


func _dismiss_offer() -> void:
	if _offer_freigeben.is_valid():
		_offer_freigeben.call()
	_offer_freigeben = Callable()
	if _offer_layer != null and is_instance_valid(_offer_layer):
		Bewegung.zu(_offer_layer)
	_offer_layer = null


## Dezenter Dauer-Knopf unten rechts: „Dungeon von X » Beitreten“ — bleibt über
## alle Szenen sichtbar, bis der Host den Dungeon verlässt oder der Gast
## beitritt. Während einer Portal-Karte des Hosts ist er gesperrt.
func _show_join_button() -> void:
	if not is_inside_tree() or _offener_dungeon.is_empty() or role != Role.GUEST \
			or _im_host_dungeon():
		return
	var gesperrt := bool(_offener_dungeon["in_portal"])
	_dismiss_join_button()
	_join_layer = CanvasLayer.new()
	_join_layer.layer = 89
	add_child(_join_layer)
	var button := Button.new()
	button.theme = UiTheme.get_theme()
	button.text = (Loc.pick("Dungeon von %s: in einer Portal-Karte", "%s's dungeon: in a portal map") if gesperrt
		else Loc.pick("Dungeon von %s » Beitreten", "%s's dungeon » Join")) % String(_offener_dungeon["host"])
	button.disabled = gesperrt
	button.custom_minimum_size = Vector2(0, 40)
	# Merksatz: Anker VOR dem Einhängen — unten rechts verankert, beide
	# Offsets auf denselben Punkt, wächst nach links/oben.
	button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	button.offset_left = -16
	button.offset_right = -16
	button.offset_top = -16
	button.offset_bottom = -16
	button.pressed.connect(func() -> void:
		_dismiss_join_button()
		request_dungeon_join())
	_join_layer.add_child(button)


func _dismiss_join_button() -> void:
	if _join_layer != null and is_instance_valid(_join_layer):
		_join_layer.queue_free()
	_join_layer = null


# --- UPnP (automatischer Port-Forwarding-Versuch) --------------------------------

func _start_upnp(port: int) -> void:
	if _upnp_thread != null and _upnp_thread.is_started():
		_upnp_thread.wait_to_finish()
	_upnp_thread = Thread.new()
	_upnp_thread.start(_upnp_worker.bind(port))


## Läuft im Thread — Ergebnisse nur per call_deferred zurückreichen.
func _upnp_worker(port: int) -> void:
	var upnp := UPNP.new()
	var found := upnp.discover()
	if found != UPNP.UPNP_RESULT_SUCCESS or upnp.get_gateway() == null \
			or not upnp.get_gateway().is_valid_gateway():
		call_deferred("_apply_upnp_result", -1, "",
			Loc.pick("Kein UPnP-Router gefunden — im LAN geht es trotzdem, für Internet-Spiele Port %d (UDP) manuell freigeben.",
				"No UPnP router found — LAN still works; for internet play forward port %d (UDP) manually.") % port)
		return
	var mapped := upnp.add_port_mapping(port, port, "MapboundDepths", "UDP")
	if mapped != UPNP.UPNP_RESULT_SUCCESS:
		call_deferred("_apply_upnp_result", -1, "",
			Loc.pick("UPnP-Portfreigabe abgelehnt — Port %d (UDP) manuell freigeben.",
				"UPnP port mapping refused — forward port %d (UDP) manually.") % port)
		return
	var address := upnp.query_external_address()
	call_deferred("_apply_upnp_result", port, address,
		Loc.pick("Port %d offen (UPnP).", "Port %d open (UPnP).") % port)


func _apply_upnp_result(mapped_port: int, address: String, status: String) -> void:
	_upnp_mapped_port = mapped_port
	external_address = address
	upnp_status = status
	roster_changed.emit()  # die Lobby lauscht darauf und zeichnet neu


func _remove_upnp(port: int) -> void:
	if _upnp_thread != null and _upnp_thread.is_started():
		_upnp_thread.wait_to_finish()
	_upnp_thread = Thread.new()
	_upnp_thread.start(func() -> void:
		var upnp := UPNP.new()
		if upnp.discover() == UPNP.UPNP_RESULT_SUCCESS:
			upnp.delete_port_mapping(port, "UDP"))
