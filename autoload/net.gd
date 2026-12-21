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
## Materialien mit nach Hause (Nachricht "gains" » eigener Spielstand),
## Dungeon-KARTEN bleiben beim Host.

signal roster_changed
signal guest_joined(guest_name: String)
signal guest_left(guest_name: String)
signal join_accepted
signal join_rejected(reason: String)
signal session_ended
signal gains_received(gains: Dictionary)
## Der Host hat eine Karte geöffnet » „Karte von (Spielername) — joinen“.
signal map_offered(host_name: String, card_name: String)
## Der Gast hat den Karten-Zustand erhalten und steht im Dungeon des Hosts.
signal map_joined
## Der Host hat Welt-Fortschritt geschickt (besiegte Gegner, Truhen, Events).
signal run_updated
## Gast-Seite: Der Host hat einen Kampf begonnen/beendet (Info-Anzeige).
signal coop_battle_started(data: Dictionary)
signal coop_battle_ended(data: Dictionary)
## Alles, was Net nicht selbst behandelt (Kampf-Beitritt — kommende
## Ausbaustufe), landet hier.
signal message_received(peer_id: int, type: String, data: Dictionary)
## Bereit-Abstimmung (Treppe, Boss, Verlassen): geöffnet/aktualisiert bzw. beendet.
signal abstimmung_geaendert(daten: Dictionary)
signal abstimmung_beendet(daten: Dictionary)

const DEFAULT_PORT := 7777
const MAX_GUESTS := 3  # Party-Größe 4 = eigener Held + bis zu 3 Gäste
## 2: Präsenz mit Ort (Stadt), Blick, Ausrüstung, Gebäude
## 3: Helden-Inventare — der Gast-Held bringt sein Inventar mit ("items" im
##    Helden-Paket), der Host nimmt Kampf-Items nur noch daraus
## 4: Wandel-Affixe (neue Affix-IDs „wandel_…“ auf der Ausrüstung der Helden)
const PROTOCOL_VERSION := 4

## Ortskennung der Präsenz ("floor"): >= 0 Dungeon-Ebene, -1 = weg,
## ORT_STADT = auf dem Stadtplatz. Stadt-Positionen gehen in Welteinheiten
## × STADT_PX über die Leitung (die Drossel rechnet in Pixeln).
const ORT_STADT := -2
const STADT_PX := 32.0
## Ausrüstung (Figur) geht nur bei Änderung mit — und spätestens so oft neu.
const AUSRUESTUNG_ALLE_MS := 3000
## Gäste, die nach dem Verbinden nie ihr "hello" schicken, fliegen raus.
const HELLO_TIMEOUT_MS := 10000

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
## "tile", "blick" (Rad), "aus" (Ausrüstung, FigurenBau), "drin" (Ort-ID eines
## betretenen Stadt-Gebäudes oder ""), "daten" (letzte Meldung, zum
## Weiterreichen)}. floor: Dungeon-Ebene, ORT_STADT oder -1 (weg).
var remote_players: Dictionary = {}

## Gast: laufender Host-Kampf, in dem MEIN Held mitkämpft ({} = keiner).
## Kommt "battle_started" an, während der Gast gerade nicht im Dungeon ist
## (Inventar, Treppe), holt ihn die Dungeon-Szene beim Zurückkommen hinein —
## sonst wartete der Host ewig auf seine Wahl (Prüfung 2026-11-09).
var laufender_kampf: Dictionary = {}

## Gast: true, sobald der Host seine Karte geschlossen hat — die Dungeon-
## Szene wirft den Gast dann sauber raus (Net räumt current_run nie selbst
## weg, damit einer laufenden Szene nicht der Boden unter den Füßen fehlt).
var coop_run_closed := false

## Laufende Bereit-Abstimmung ({} = keine): {"id", "art", "floor", "von",
## "teilnehmer": [Namen], "ja": [Namen]} — der Host führt sie.
var abstimmung: Dictionary = {}
var _abstimmung_naechste := 1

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
## Dauerhafter „Joinen“-Knopf unten rechts, solange die Host-Karte offen ist
## (Angebot weggeklickt ≠ Chance vertan).
var _join_layer: CanvasLayer
## Gast: aktuell offene Karte des Hosts ({"host", "card_name"}, leer = keine).
var _open_map: Dictionary = {}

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
func award_guest(peer_id: int, gains: Dictionary) -> void:
	if role != Role.HOST or not _guests.has(peer_id):
		return
	_send(_guests[peer_id]["peer"], "gains", gains)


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


## Host: Gäste, deren SPIELER gerade auf dieser Dungeon-Ebene steht —
## nur deren Helden werden in Kämpfe hineingezogen (Design-Regel).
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


# --- Gast --------------------------------------------------------------------

## Verbindet zum Host und bringt `hero` mit (wird serialisiert übertragen;
## das lokale Original bleibt unberührt im eigenen Spielstand).
func join_game(ip: String, port: int, hero: Combatant) -> bool:
	if role != Role.OFFLINE:
		stop()
	if hero == null:
		return false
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


# --- Karten teilen & Welt-Sync (Slice 2) ----------------------------------------

## Host: "Karte von (Spielername) — joinen" an alle Gäste schicken.
func notify_map_opened() -> void:
	if role != Role.HOST:
		return
	var gs := _game_state()
	if gs == null or gs.current_run.is_empty():
		return
	broadcast("map_opened", _map_offer_data(gs))


func notify_map_closed() -> void:
	if role != Role.HOST:
		return
	broadcast("map_closed", {})
	dungeon_praesenz_loeschen()


## Host: Welt-Fortschritt (besiegte Gegner, Truhen, Events, Boss) an alle
## Gäste — kleine Listen, darum einfach komplett schicken.
func notify_run_update() -> void:
	if role != Role.HOST:
		return
	var gs := _game_state()
	if gs == null or gs.current_run.is_empty():
		return
	broadcast("run_update", _run_state_data(gs))


## Gast: den Karten-Beitritt anfragen (Antwort kommt als "map_state").
func request_map_join() -> void:
	held_abgleichen()
	send_to_host("join_map", {})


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


## Gast: Dungeon des Hosts verlassen (Esc / eigener Entschluss).
func leave_map() -> void:
	if role == Role.GUEST:
		# Session-Name (ggf. mit Beinamen) — sonst bliebe beim Host ein Phantom.
		send_to_host("pos", {"name": my_hero_name(), "floor": -1, "x": 0, "y": 0})
	var gs := _game_state()
	if gs != null and gs.coop_guest_run:
		gs.koop_lauf_beenden()
	laufender_kampf = {}
	coop_run_closed = false
	dungeon_praesenz_loeschen()
	praesenz_erneuern()
	# Die Karte des Hosts ist womöglich weiter offen » Wiedereinstieg anbieten.
	_show_join_button()


## Jeden Frame von Dungeon und Stadt gerufen — Net drosselt selbst
## (max. ~12/s, nur bei Bewegung, Orts- oder Gebäudewechsel). `blick` =
## Drehung der Figur (Rad), `drin` = betretenes Stadt-Gebäude ("" = draußen).
func update_presence(pos: Vector2, floor_index: int, blick := 0.0, drin := "") -> void:
	if role == Role.OFFLINE:
		return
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


func _map_offer_data(gs: Node) -> Dictionary:
	var card: DungeonCard = gs.current_run["card"]
	return {"host": _host_name(), "card_name": card.display_name,
		"card_namen": {"display_name": card.display_name, "biome": card.biome,
			"name_teile": card.name_teile.duplicate(), "name_key": card.name_key}}


func _run_state_data(gs: Node) -> Dictionary:
	# "opened" (Truhen) wird bewusst NICHT geteilt: Truhen sind PRO SPIELER —
	# jeder darf sie öffnen, ohne sie dem anderen wegzunehmen (Spieltest).
	var run: Dictionary = gs.current_run
	return {
		# Ebene des Hosts: Gäste steigen dort ein, und der Welt-Zustand
		# (besiegte Gegner, Boss) gilt nur für diese Ebene.
		"floor": int(run.get("floor", 0)),
		"defeated": run.get("defeated", []),
		"boss_defeated": run.get("boss_defeated", false),
		# Dynamische Gegner: der Host würfelt, die Gäste übernehmen den Bestand.
		"gegner_by_floor": run.get("gegner_by_floor", {}),
	}


## Gast: Karten-Zustand des Hosts als eigenen (rein clientseitigen) Run
## übernehmen — das Layout kommt deterministisch aus dem Karten-Seed.
func _apply_map_state(data: Dictionary) -> void:
	var gs := _game_state()
	if gs == null:
		return
	var card := DungeonCard.from_dict(data.get("card", {}))
	var run := {
		"card": card,
		# Einstieg auf der Ebene des Hosts (nicht immer Ebene 1 — sonst kam der
		# Gast nie in seine Kämpfe, Prüfung 2026-11-09).
		"floor": maxi(0, int(data.get("floor", 0))),
		"defeated": [],
		"opened": [],
		"events_used": [],
		"player_pos": Vector2.ZERO,
		"boss_defeated": false,
		"explored_by_floor": {},
		"bilanz": gs.neue_bilanz(),
	}
	gs.koop_lauf_beginnen(run)  # eigener Run wird beiseitegelegt, nicht gelöscht
	_apply_run_state(data)
	coop_run_closed = false
	map_joined.emit()
	if is_inside_tree():
		# Die Blende wie GameState über den Baum geholt, nicht beim Autoload-Namen genannt.
		var blende := get_node("/root/Blende")
		blende.zu("res://scenes/dungeon/dungeon_scene.tscn", blende.Art.ORT)


func _apply_run_state(data: Dictionary) -> void:
	var gs := _game_state()
	if gs == null or gs.current_run.is_empty():
		return
	var run: Dictionary = gs.current_run
	# Welt-Zustand des Hosts gilt nur auf SEINER Ebene — steht der Gast
	# woanders, behält er seinen eigenen (sonst verschwand z. B. sein Boss).
	if data.has("floor") and int(data["floor"]) != int(run.get("floor", 0)):
		return
	# "opened" bleibt lokal (Truhen pro Spieler) — nur Gegner/Events/Boss
	# sind geteilter Welt-Zustand.
	for key in ["defeated"]:
		var ids: Array = []
		for id in data.get(key, []):
			ids.append(int(id))
		run[key] = ids
	run["boss_defeated"] = bool(data.get("boss_defeated", false))
	if data.has("gegner_by_floor"):
		run["gegner_by_floor"] = (data["gegner_by_floor"] as Dictionary).duplicate(true)
	run_updated.emit()


func _apply_pos(data: Dictionary) -> void:
	var who := String(data.get("name", ""))
	if who == "" or who == my_hero_name():
		return
	var ort := int(data.get("floor", -1))
	if ort < 0 and ort != ORT_STADT:
		remote_players.erase(who)
		return
	var vorher: Dictionary = remote_players.get(who, {})
	var aus: Dictionary = data.get("aus", vorher.get("aus", {}))
	var daten := data.duplicate()
	daten["aus"] = aus  # zum Weiterreichen an Nachzügler immer vollständig
	remote_players[who] = {
		"pos": Vector2(float(data.get("x", 0)), float(data.get("y", 0))),
		"floor": ort,
		"tile": int(data.get("tile", -1)),
		"blick": float(data.get("blick", 0.0)),
		"aus": aus,
		"drin": String(data.get("drin", "")),
		"daten": daten,
	}


## Gast: die gerade offene Karte des Hosts ({"host", "card_name"}, {} = keine).
func offene_karte() -> Dictionary:
	return _open_map


## Dungeon-Präsenzen vergessen (Karte zu / verlassen) — wer in der Stadt
## steht, bleibt sichtbar.
func dungeon_praesenz_loeschen() -> void:
	for who in remote_players.keys():
		if int(remote_players[who]["floor"]) >= 0:
			remote_players.erase(who)


## Mitspieler an einem Ort (Dungeon-Ebene oder ORT_STADT).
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
## Abstimmung, Mitspieler, Roster, offene Karte, Angebot und Beitritts-Knopf.
## Sonst blockierte eine alte Abstimmung nach dem Neuverbinden Treppe und
## Boss, und Phantom-Figuren blieben stehen (Prüfung 2026-11-09).
func _sitzung_aufraeumen() -> void:
	abstimmung = {}
	remote_players.clear()
	roster = []
	_open_map = {}
	coop_run_closed = false
	laufender_kampf = {}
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
	if role == Role.HOST:
		_kick_silent_peers()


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
	var type := String(parsed.get("t", ""))
	var data: Dictionary = parsed.get("d", {}) if parsed.get("d", {}) is Dictionary else {}
	if role == Role.HOST:
		_handle_host_message(peer, type, data)
	else:
		_handle_guest_message(type, data)


# --- Nachrichten: Host-Seite --------------------------------------------------

func _handle_host_message(peer: ENetPacketPeer, type: String, data: Dictionary) -> void:
	var peer_id := _peer_id_of(peer)
	if peer_id < 0:
		return
	match type:
		"hello":
			_handle_hello(peer_id, peer, data)
		"join_map":
			var gs := _game_state()
			if gs != null and not gs.current_run.is_empty():
				var state := _run_state_data(gs)
				state["card"] = gs.current_run["card"].to_dict()
				_send(peer, "map_state", state)
			else:
				_send(peer, "map_closed", {})
		"guest_event":
			_apply_guest_event(peer_id, data)
		"hero_sync":
			var gast_held: Combatant = _guests[peer_id].get("hero")
			if gast_held != null and data.get("hero") is Dictionary:
				var neu := Combatant.from_dict(data["hero"])
				if neu != null:
					gast_held.abgleichen(neu)
		"vote_request":
			_abstimmung_anfrage(peer_id, data)
		"vote_answer":
			if int(data.get("id", -1)) == int(abstimmung.get("id", -2)):
				_stimme(String(_guests[peer_id]["name"]), bool(data.get("ja", false)))
		"pos":
			_apply_pos(data)
			# Der Host ist die Drehscheibe: Gast-Positionen an alle ANDEREN
			# Gäste weiterreichen.
			for other_id in _guests:
				if other_id != peer_id and _guests[other_id]["hero"] != null:
					_send(_guests[other_id]["peer"], "pos", data)
		_:
			message_received.emit(peer_id, type, data)


func _handle_hello(peer_id: int, peer: ENetPacketPeer, data: Dictionary) -> void:
	if int(data.get("version", 0)) != PROTOCOL_VERSION:
		_reject(peer, Loc.pick("Spielversionen passen nicht zusammen.",
			"Game versions do not match."))
		return
	var gs := _game_state()
	if gs == null or gs.party.size() >= HeroLibrary.MAX_PARTY_SIZE:
		_reject(peer, Loc.pick("Die Party des Hosts hat keinen freien Platz.",
			"The host's party has no free slot."))
		return
	var hero := Combatant.from_dict(data.get("hero", {}))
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
	# Läuft beim Host schon eine Karte, bekommt der Neuankömmling das
	# Beitritts-Angebot sofort.
	if not gs.current_run.is_empty():
		_send(peer, "map_opened", _map_offer_data(gs))
	# Wer schon wo steht: letzte Meldungen der anderen Gäste, und die eigene
	# Präsenz geht beim nächsten Bild sofort raus (auch im Stand).
	for wer in remote_players:
		if remote_players[wer].has("daten"):
			_send(peer, "pos", remote_players[wer]["daten"])
	praesenz_erneuern()
	guest_joined.emit(_guests[peer_id]["name"])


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
			roster = data.get("roster", [])
			_net_name = String(data.get("your_name", _net_name))
			roster_changed.emit()
			join_accepted.emit()
		"reject":
			join_rejected.emit(String(data.get("reason", "?")))
			# Der Host trennt gleich von sich aus (peer_disconnect_later).
		"roster":
			roster = data.get("list", [])
			roster_changed.emit()
		"gains":
			_apply_gains(data)
		"item_used":
			# Der Host hat im Kampf ein Item aus dem Inventar meines Helden
			# eingesetzt (an seiner Kopie): hier beim Original abziehen. Hier und
			# nicht in der Kampfansicht — die Meldung zählt auch, wenn die gerade
			# geschlossen ist.
			var held := my_local_hero()
			if held != null and held.item_nehmen(StringName(String(data.get("id", "")))) and autosave:
				_game_state().save_game()
		"map_opened":
			# Kartenname in der eigenen Sprache aus den Namens-Teilen des Hosts.
			var card_name := String(data.get("card_name", "?"))
			if data.get("card_namen", null) is Dictionary:
				var gebaut := DungeonCard.from_dict(data["card_namen"]).display_name
				if not gebaut.is_empty():
					card_name = gebaut
			_open_map = {"host": String(data.get("host", "?")), "card_name": card_name}
			_dismiss_join_button()  # das Modal übernimmt
			map_offered.emit(String(data.get("host", "?")), card_name)
			_show_offer_ui(String(data.get("host", "?")), card_name)
		"map_closed":
			_open_map = {}
			_dismiss_offer()
			_dismiss_join_button()
			coop_run_closed = true
			dungeon_praesenz_loeschen()
		"map_state":
			_dismiss_offer()
			_dismiss_join_button()
			_apply_map_state(data)
		"run_update":
			_apply_run_state(data)
		"pos":
			_apply_pos(data)
		"battle_started":
			if my_hero_name() in (data.get("fighters", []) as Array):
				laufender_kampf = data
			coop_battle_started.emit(data)
		"battle_ended":
			laufender_kampf = {}
			coop_battle_ended.emit(data)
		"vote_open":
			abstimmung = data
			abstimmung_geaendert.emit(abstimmung)
		"vote_result":
			abstimmung = {}
			abstimmung_beendet.emit(data)
		_:
			message_received.emit(0, type, data)


# --- Bereit-Abstimmung (Treppe, Boss, Verlassen) -----------------------------------
# Betrifft eine Aktion mehrere Spieler, entscheiden alle gemeinsam: Treppe und
# Boss die Spieler auf derselben Ebene, Verlassen alle im Dungeon. Ein Nein
# beendet die Abstimmung. Wer allein ist, handelt sofort.

## Heldennamen der Spieler auf einer Ebene (eigener eingeschlossen).
func spieler_auf_ebene(floor_index: int) -> Array:
	var out: Array = []
	if _pos_last_floor == floor_index:
		out.append(my_hero_name())
	for name in remote_players:
		if int(remote_players[name].get("floor", -99)) == floor_index and name not in out:
			out.append(name)
	return out


## Alle Spieler, die gerade im Dungeon sind (Ebene ≥ 0).
func spieler_im_dungeon() -> Array:
	var out: Array = []
	if _pos_last_floor >= 0:
		out.append(my_hero_name())
	for name in remote_players:
		if int(remote_players[name].get("floor", -99)) >= 0 and name not in out:
			out.append(name)
	return out


func teilnehmer_fuer(art: String, floor_index: int) -> Array:
	return spieler_im_dungeon() if art == "verlassen" else spieler_auf_ebene(floor_index)


## Abstimmung anstoßen — false = niemand sonst betroffen, sofort handeln.
func abstimmung_starten(art: String, floor_index: int) -> bool:
	if role == Role.OFFLINE:
		return false
	if not abstimmung.is_empty():
		return true  # es läuft schon eine
	var teilnehmer := teilnehmer_fuer(art, floor_index)
	if my_hero_name() not in teilnehmer:
		teilnehmer.append(my_hero_name())
	if teilnehmer.size() <= 1:
		return false
	if role == Role.GUEST:
		send_to_host("vote_request", {"art": art, "floor": floor_index})
		return true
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
	var art := String(data.get("art", ""))
	var floor_index := int(data.get("floor", -1))
	var teilnehmer := teilnehmer_fuer(art, floor_index)
	if von not in teilnehmer:
		teilnehmer.append(von)
	if teilnehmer.size() <= 1:
		_send(_guests[peer_id]["peer"], "vote_result",
			{"art": art, "floor": floor_index, "von": von, "teilnehmer": [von], "ok": true, "nein": ""})
		return
	_abstimmung_eroeffnen(art, floor_index, von, teilnehmer)


func _abstimmung_eroeffnen(art: String, floor_index: int, von: String, teilnehmer: Array) -> void:
	abstimmung = {"id": _abstimmung_naechste, "art": art, "floor": floor_index, "von": von,
		"teilnehmer": teilnehmer, "ja": [von]}
	_abstimmung_naechste += 1
	_abstimmung_senden("vote_open", abstimmung)
	abstimmung_geaendert.emit(abstimmung)


func _abstimmung_senden(type: String, daten: Dictionary) -> void:
	for peer_id in _guests:
		if String(_guests[peer_id]["name"]) in daten.get("teilnehmer", []):
			_send(_guests[peer_id]["peer"], type, daten)


func _stimme(name: String, ja: bool) -> void:
	if abstimmung.is_empty() or name not in abstimmung["teilnehmer"]:
		return
	if not ja:
		_abstimmung_beenden(false, name)
		return
	if name not in abstimmung["ja"]:
		abstimmung["ja"].append(name)
	if abstimmung["ja"].size() >= abstimmung["teilnehmer"].size():
		_abstimmung_beenden(true, "")
	else:
		_abstimmung_senden("vote_open", abstimmung)
		abstimmung_geaendert.emit(abstimmung)


func _abstimmung_beenden(ok: bool, nein_von: String) -> void:
	var ende := abstimmung.duplicate(true)
	ende["ok"] = ok
	ende["nein"] = nein_von
	_abstimmung_senden("vote_result", ende)
	abstimmung = {}
	abstimmung_beendet.emit(ende)


## Host: Ein Gast hat einen Schrein oder Opferstein benutzt (Events sind pro
## Spieler, DQ9-Grotten) — die Wirkung trifft seinen Helden, dessen Werte der
## Host hält. Kraft/Schutz segnen den nächsten Kampf.
func _apply_guest_event(peer_id: int, data: Dictionary) -> void:
	var hero := guest_hero(peer_id)
	var gs := _game_state()
	if hero == null or gs == null or not hero.is_alive():
		return
	match String(data.get("art", "")):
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
## direkt in den EIGENEN Spielstand (Karten bleiben beim Host).
func _apply_gains(gains: Dictionary) -> void:
	var gs := _game_state()
	if gs == null:
		return
	var xp := int(gains.get("xp", 0))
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
	gs.gold += int(gains.get("gold", 0))
	gs.bilanz_add("gold", int(gains.get("gold", 0)))
	var mats: Dictionary = gains.get("materials", {})
	for id_str in mats:
		gs.add_material(StringName(id_str), int(mats[id_str]))
		gs.bilanz_add("materialien", int(mats[id_str]))
	var funde: Array[ItemInstance] = []
	for item_data in gains.get("items", []):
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
	# Eigene Karten (Belohnungs- und Schatzkarten) ins eigene Kartenlager.
	var karten_namen: Array = []
	var karten_voll := 0
	for karten_data in gains.get("karten", []):
		var karte := DungeonCard.from_dict(karten_data)
		if gs.add_card(karte):
			karten_namen.append("%s (%d)" % [karte.display_name, karte.tier])
		else:
			karten_voll += 1
	gains["karten_namen"] = karten_namen
	gains["karten_voll"] = karten_voll
	if autosave:
		gs.save_game()
	gains_received.emit(gains)


# --- Helfer ---------------------------------------------------------------------

func _send(peer: ENetPacketPeer, type: String, data: Dictionary) -> void:
	var bytes := JSON.stringify({"t": type, "d": data}).to_utf8_buffer()
	peer.send(0, bytes, ENetPacketPeer.FLAG_RELIABLE)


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


# --- „Karte von X — joinen“: Overlay über jeder Szene ----------------------------

func _show_offer_ui(host_name: String, card_name: String) -> void:
	if not is_inside_tree():
		return
	var gs := _game_state()
	# Wer schon im Dungeon des Hosts steht, braucht kein neues Angebot.
	if gs != null and gs.coop_guest_run and not coop_run_closed:
		return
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
	label.text = Loc.pick("Karte von %s:\n„%s“", "Map from %s:\n\"%s\"") % [host_name, card_name]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	var join := Button.new()
	join.text = Loc.pick("Joinen", "Join")
	join.custom_minimum_size = Vector2(120, 40)
	join.pressed.connect(func() -> void:
		_dismiss_offer()
		request_map_join())
	buttons.add_child(join)
	var later := Button.new()
	later.text = Loc.pick("Später", "Later")
	later.custom_minimum_size = Vector2(120, 40)
	later.pressed.connect(func() -> void:
		# Weggeklickt ≠ vertan: der Dauer-Knopf unten rechts bleibt,
		# solange die Karte des Hosts offen ist.
		_dismiss_offer()
		_show_join_button())
	buttons.add_child(later)
	# Tastatur bleibt im Angebot, solange es über der Szene liegt.
	_offer_freigeben = UiTheme.fokus_einsperren(root)
	join.grab_focus.call_deferred()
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


## Dezenter Dauer-Knopf unten rechts: „Karte von X » Joinen“ — bleibt über
## alle Szenen sichtbar, bis die Karte geschlossen oder beigetreten wird.
func _show_join_button() -> void:
	if not is_inside_tree() or _open_map.is_empty() or role != Role.GUEST:
		return
	var gs := _game_state()
	if gs != null and gs.coop_guest_run and not coop_run_closed:
		return  # steht schon im Dungeon des Hosts
	_dismiss_join_button()
	_join_layer = CanvasLayer.new()
	_join_layer.layer = 89
	add_child(_join_layer)
	var button := Button.new()
	button.theme = UiTheme.get_theme()
	button.text = Loc.pick("Karte von %s » Joinen", "Map from %s » Join") \
		% String(_open_map.get("host", "?"))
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
		request_map_join())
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
