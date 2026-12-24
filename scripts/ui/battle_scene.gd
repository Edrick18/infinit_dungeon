extends Control
## Kampfszene: klassische JRPG-Ansicht — Gegner oben, Party unten,
## Aktionsmenü rechts, Kampflog in der Mitte. Die UI wird komplett im Code
## aufgebaut; dahinter läuft die 3D-Arena (KampfBuehne3D), deren Figuren
## sich auf Platzhalter in den Gegner-Panels stellen (STIL-3D.md 7c).

const MAIN_SCENE := "res://scenes/main.tscn"
const DUNGEON_SCENE := "res://scenes/dungeon/dungeon_scene.tscn"
## Pause zwischen den Aktionen der Rundenauflösung — bewusst gemächlich,
## damit man (auch im Co-op) nachvollziehen kann, was passiert.
const ACTION_DELAY := 0.9

## Typ-Chips (Pokémon-Stil): Farbe je Angriffselement des Gegners.
## Dieselben Elementfarben wie Effekte und Figuren-Akzente (Stil3D).
const ELEMENT_CHIP_COLORS := Stil3D.ELEMENT_FARBEN
const UNDEAD_CHIP_COLOR: Color = Stil3D.PAL["knochen"]

## Was das Element im Kampf bedeutet (Tooltip auf dem Gegner-Panel).
## Element-Hinweise im Gegner-Tooltip (Funktion statt Konstante: Sprache
## wird beim Aufruf gewählt).
static func element_hinweis(element: int) -> String:
	match element:
		Enums.Element.FIRE: return Loc.pick("Feuer: Direktschaden und Brand-Stacks (halbieren sich pro Runde).",
			"Fire: direct damage and burn stacks (halved every round).")
		Enums.Element.POISON: return Loc.pick("Gift: etwas Direktschaden und permanente Gift-Stacks, bis sie kuriert werden.",
			"Poison: some direct damage and permanent poison stacks until cured.")
		Enums.Element.ICE: return Loc.pick("Eis: kann einfrieren (zerschmetterbar) oder verlangsamen.",
			"Ice: can freeze (shatterable) or slow.")
		Enums.Element.LIGHTNING: return Loc.pick("Blitz: springt auf ein weiteres Ziel über, kann betäuben.",
			"Lightning: jumps to another target, can stun.")
		Enums.Element.HOLY: return Loc.pick("Heilig: sehr effektiv gegen Untote.", "Holy: very effective against undead.")
		Enums.Element.WATER: return Loc.pick("Wasser: durchnässt das Ziel (Blitz, Eis und Erde wirken dann stärker) und löscht den halben Brand.",
			"Water: soaks the target (lightning, ice and earth then work better) and puts out half the burn.")
		Enums.Element.EARTH: return Loc.pick("Erde: rechnet gegen Rüstung als Stumpf und zertrümmert sie.",
			"Earth: reduced by armor as blunt, and shatters it.")
		Enums.Element.DARK: return Loc.pick("Dunkel: raubt Leben und verflucht (+ erlittener Schaden).",
			"Dark: drains life and curses (+ damage taken).")
	return ""

var battle := Battle.new()

## Gesetzt, wenn der Kampf aus dem Dungeon kam (statt aus dem Menü-Testkampf).
var _dungeon_context: Dictionary = {}

## Co-op: peer_ids der Gäste, deren Held mitkämpft (gleiche Ebene) — sie
## bekommen nach dem Sieg ihr eigenes Beute-Paket (XP/Gold/Items/Materialien).
var _coop_fighters: Array = []
## Die tatsächlich kämpfende Party (im Co-op ohne Gast-Helden anderer Ebenen).
var _fighting_party: Array[Combatant] = []

## Log-Zeile für einen aktiven Schrein-Segen (nach dem UI-Aufbau ausgegeben).
var _blessing_note := ""

var _active: Combatant = null
var _pending_skill: Skill = null  # null = Basisangriff
var _selecting_target := false

## Kommandophase (DQ-Stil): erst wählen ALLE Spieler ihre Aktion, dann läuft
## die Runde in Temporeihenfolge ab. Combatant » Plan ({"kind", "skill", …}).
var _plans := {}
## Noch unentschiedene, lokal gesteuerte Helden (in Wahl-Reihenfolge).
var _pending_local: Array[Combatant] = []
## Bereits gewählte lokale Helden — für „Befehl ändern“.
var _local_done: Array[Combatant] = []
## Co-op: Held » peer_id — wir warten auf die Wahl dieses Mitspielers.
var _awaiting_remote := {}
## Co-op: stabile Netz-IDs aller Kämpfer (die Arrays verschieben sich).
var _net_ids := {}
var _next_net_id := 0
## true, solange die Runde abläuft (keine Befehls-Menüs).
var _resolving := false
## Boss » zuletzt gezeigter Schadensfaktor im Taumeln (_taumel_faktor_jetzt).
var _taumel_faktoren := {}

## Zeiger-Gedächtnis: Held » {"befehl", "skill", "gegner", "verbuendeter",
## "item"} seiner letzten Wahl. Bestimmt nur den Startfokus der Menüs; jeder
## Befehl wird weiter bestätigt. Lebt in der Szene, beginnt also in jedem
## Kampf leer.
var _zeiger := {}
## Bestätigen-Taste während der Rundenauflösung: einmal gedrückt kürzt sie die
## nächste Lesepause ab, gehalten jede weitere.
var _weiter_gedrueckt := false
var _weiter_gehalten := false
## Bis zu diesem Zeitpunkt (ms) schlucken Befehlsphase und Ergebnisfenster die
## Bestätigen-Taste: Wer Pausen wegdrückt, soll mit dem nächsten Druck weder
## einen Befehl bestätigen noch „Weiter“ auslösen.
var _bestaetigen_gesperrt_bis := 0
const BESTAETIGEN_SPERRE_MS := 250
## Auftritt eines großen Bosses (GrosseBosse): Solange er läuft, wartet das
## eigene Befehlsmenü. Gäste im Co-op warten nicht mit.
signal auftritt_fertig
var _auftritt_laeuft := false
var _auftritt_banner: Control
## Lesepausen dieses Kampfs: alle und die davon abgekürzten (Selftest).
var _pausen := {"alle": 0, "gekuerzt": 0}

## Combatant » {"root", "hp", "mp" (nur Party), "status"}
var _panels := {}
## Combatant » Button (nur Gegner, für die Zielauswahl)
var _enemy_buttons := {}

var _info_label: Label
var _enemy_row: HBoxContainer
var _party_row: HBoxContainer
var _action_box: VBoxContainer
var _log_label: RichTextLabel
## Effekt-Ereignisse der laufenden Aktion (Battle.effekt), siehe _effekte_abspielen.
var _fx_puffer: Array = []
## true, sobald die Kampf-Effekte dieser Aktion eigene Klänge gespielt haben.
var _effekt_klang := false
## Ziele, deren Schaden die Kampf-Effekte schon Treffer für Treffer gezeigt haben.
var _zahl_ziele: Dictionary = {}
## Ziel » Merkmale seines Brand-/Gift-/Blutungs-Ticks (Farbe der Zahl).
var _tick_merkmale: Dictionary = {}
## Gegner unter dem Mauszeiger — für den Ring am Boden während der Zielwahl.
var _ziel_maus: Combatant = null
## Boss-Sieg: So viele Sekunden wartet das Ergebnisfenster auf den Zerfall des
## Bosses (0 = erscheint sofort); Klänge nach der Fanfare rücken mit.
var _ergebnis_verzug := 0.0
## Der Zug, der den Kampf beendet hat, ist samt Effekten und Zahlen gezeigt.
var _letzter_zug_gezeigt := false
## Gegner-Panel: Mindestbreite und Höhe unter einer 64 px hohen Figur (Schild,
## Vorschau, Status), dazu die Luft unter der Figur (KampfUi.figur_luft). Die
## Panels sind um SCHILD_ZUGABE breiter als die Figur braucht und stehen dafür
## um denselben Betrag enger (GEGNER_ABSTAND statt 32). Ist in der Reihe Platz,
## gleicht KampfUi.gegnerreihe_einpassen sie auf SCHILD_WUNSCH an.
const GEGNER_BREITE := 132.0
const GEGNER_HOEHE := 168.0
const GEGNER_ABSTAND := 8
const SCHILD_ZUGABE := 32.0 - GEGNER_ABSTAND
var _turn_bar: HBoxContainer
var _buehne: KampfBuehne3D
## Porträt-Renderer für Zugleiste/Party (statisch, weil _make_sprite statisch ist).
static var _studio: PortraitStudio


func _ready() -> void:
	# Fenster-X im Kampf speichert diesen Stand (GameState._notification).
	GameState.stand_vor_kampf_merken()
	theme = UiTheme.get_theme()
	_build_layout()

	# Party kommt aus dem GameState (dort ggf. in der Werkstatt umgebaut).
	var party: Array[Combatant] = GameState.party
	var foes: Array[Combatant]
	if not GameState.pending_battle.is_empty():
		_dungeon_context = GameState.pending_battle
		GameState.pending_battle = {}
		foes = _dungeon_context["enemies"]
		# Co-op (Host): Gast-Helden kämpfen nur mit, wenn ihr Spieler auf
		# DERSELBEN Ebene bzw. in derselben Portal-Karte steht (Design-Regel
		# „reingezogen auf gleicher Ebene“). Der Host steuert den Kampf für alle.
		if Net.role == Net.Role.HOST:
			_coop_fighters = Net.guests_on_floor(GameState.ort_id_aktuell())
			var filtered: Array[Combatant] = []
			for member in GameState.party:
				if member.has_meta(&"guest_peer") \
						and int(member.get_meta(&"guest_peer")) not in _coop_fighters:
					continue
				filtered.append(member)
			party = filtered
			var fighter_names: Array = []
			for peer_id in _coop_fighters:
				fighter_names.append(Net.guest_name(peer_id))
			Net.broadcast("battle_started", {"host": Net.my_hero_name(),
				"fighters": fighter_names, "is_boss": _dungeon_context["is_boss"]})
		# Attrition im Dungeon: Statuseffekte weg, aber Wunden bleiben.
		for member in party:
			member.reset_for_battle(false)
		# Schrein-Segen (Dungeon-Event): wirkt genau auf den nächsten Kampf.
		if GameState.current_run.has("blessing"):
			var blessing: StringName = GameState.current_run["blessing"]
			GameState.current_run.erase("blessing")
			var segen := DungeonGenerator.segen_status(blessing)
			if not segen.is_empty():
				for member in party:
					if member.is_alive():
						member.add_status(segen[0], DungeonGenerator.SEGEN_RUNDEN, segen[1])
				_blessing_note = DungeonGenerator.segen_notiz(blessing)
	else:
		for member in party:
			member.reset_for_battle(true)
		# Menü-Testkampf: zufällige Baukasten-Gruppe auf Stufe 1.
		var card := DungeonCard.new()
		card.seed = randi()
		card.tier = 1
		card.biome = Enums.Biome.FOREST
		var rng := RandomNumberGenerator.new()
		rng.seed = card.seed
		foes = EnemyFactory.make_encounter(card, rng)
	_fighting_party = party
	# Was die Regel eines großen Bosses beim Start meldet, kommt nach der
	# Auftrittsmeldung ins Log.
	var start_zeilen: Array[String] = []
	var merken := func(text: String) -> void: start_zeilen.append(text)
	battle.log_line.connect(merken)
	battle.battle_ended.connect(_on_battle_ended)
	battle.battle_fled.connect(_on_battle_fled)
	battle.combatant_added.connect(_on_combatant_added)
	battle.combatant_removed.connect(_on_combatant_removed)
	battle.element_reaktion.connect(_on_element_reaktion)
	battle.eigenheit_ausgeloest.connect(_on_eigenheit)
	battle.eigenheit_gekontert.connect(_eigenheit_entdecken)
	battle.effekt.connect(func(daten: Dictionary) -> void: _fx_puffer.append(daten))
	battle.start(party, foes)
	battle.log_line.disconnect(merken)
	battle.log_line.connect(_on_log)
	battle.ueberraschung = int(_dungeon_context.get("ueberraschung", Battle.KEINE_UEBERRASCHUNG))

	# Co-op: stabile Netz-IDs für den Kampf-Sync + Gast-Nachrichten abonnieren.
	for combatant in battle.players:
		_assign_net_id(combatant)
	for combatant in battle.enemies:
		_assign_net_id(combatant)
	if Net.role == Net.Role.HOST and not _coop_fighters.is_empty():
		Net.message_received.connect(_on_net_message)
		Net.guest_left.connect(_on_guest_left)

	for enemy in foes:
		_gegner_einreihen(enemy)
	for member in party:
		_party_row.add_child(_make_party_panel(member))

	_refresh_all()
	_on_log(KampfUi.auftritt_meldung(foes.map(func(f: Combatant) -> String: return f.display_name)))
	for zeile in start_zeilen:
		_on_log(zeile)
	if not _blessing_note.is_empty():
		_on_log(_blessing_note)
	var karte := _regel_karte()
	var musik_biom: Enums.Biome = karte.biome if karte != null else Enums.Biome.FOREST
	Music.play(&"boss" if battle.has_boss() else Music.kampf_track(musik_biom))
	Sfx.play(&"kampf_start")
	Settings.kampf_tempo_anwenden(true)
	# Sonderregel Manaflut: alle MP-Kosten halbiert (Helden und Gegner).
	var mana_faktor: float = Sonderregeln.kosten_mult(karte) if karte != null else 1.0
	_mana_faktor = mana_faktor
	for kaempfer in battle.players + battle.enemies:
		kaempfer.kosten_mult = mana_faktor
	# Sonderregel Polarität: Element-Schwächen/-Resistenzen der Gegner verstärkt.
	for gegner in battle.enemies:
		Sonderregeln.polaritaet_anwenden(karte, gegner)
	if battle.has_boss():
		_boss_auftritt()
	# Die Banner klingen kurz nach dem Kampfbeginn (kampf_start läuft noch).
	if battle.ueberraschung == Battle.ERSTSCHLAG:
		KampfUi.banner(self, Loc.pick("Erstschlag!", "Preemptive strike!"), UiTheme.GOLD,
			&"bestaetigen", KampfUi.BANNER_KLANG_NACH)
	elif battle.ueberraschung == Battle.HINTERHALT:
		KampfUi.banner(self, Loc.pick("Hinterhalt!", "Ambush!"), UiTheme.ACCENT,
			&"hinterhalt", KampfUi.BANNER_KLANG_NACH)
	# Großer Boss: Die Befehlsphase beginnt nach seinem Auftritt. Mit Gästen
	# beginnt sie sofort (sie wählen an ihrem Bildschirm), nur das eigene Menü
	# wartet (_show_next_local).
	if _auftritt_laeuft and _coop_fighters.is_empty():
		await auftritt_fertig
	_begin_command_phase()


## Onboarding: erklärt beim allerersten Kampf die Kommandophase. Erst wenn sie
## offen ist, also bei einem Hinterhalt nach der Runde der Gegner und bei einem
## großen Boss nach seinem Auftritt.
func _kampf_hinweis() -> void:
	if battle.is_over or _resolving or _auftritt_laeuft or not GameState.first_time("kampf"):
		return
	UiTheme.show_hint(self, Loc.pick("Dein erster Kampf", "Your first battle"),
		Loc.pick("Erst wählen ALLE Helden ihre Befehle — dann läuft die Runde nach Tempo ab.\n\nVERTEIDIGEN halbiert Schaden, KONZENTRIEREN lädt den nächsten Angriff auf, und FLIEHEN klappt nie gegen Bosse. Die Leiste oben zeigt die Zugreihenfolge.",
		"First ALL heroes choose their commands — then the round plays out by speed.\n\nDEFEND halves damage, FOCUS charges your next attack, and FLEEING never works against bosses. The bar at the top shows the turn order."))


# --- Kampfablauf: Kommandophase » Rundenauflösung (DQ-Stil) -------------------
# Erst wählen ALLE Spieler ihre Aktion (lokal + Co-op-Mitspieler parallel an
# ihren Bildschirmen), dann läuft die Runde in Temporeihenfolge ab — mit
# Pausen, damit jeder nachvollziehen kann, was passiert.

func _begin_command_phase() -> void:
	if battle.is_over:
		return
	# Sonderregel Nachschub: für Gefallene rückt evtl. ein neuer Gegner nach.
	if not _dungeon_context.is_empty() and battle.round_number > 0:
		Sonderregeln.nachschub(battle, _regel_karte(), int(GameState.current_run.get("floor", 0)), battle.rng)
	# Hinterhalt: in Runde 1 handeln nur die Gegner — keine Befehle zu wählen.
	if battle.round_number == 0 and battle.ueberraschung == Battle.HINTERHALT:
		_plans.clear()
		_pending_local.clear()
		_local_done.clear()
		_awaiting_remote.clear()
		_refresh_all()
		_broadcast_state()
		_resolve_round()
		return
	_resolving = false
	_plans.clear()
	_pending_local.clear()
	_local_done.clear()
	_awaiting_remote.clear()
	for member in battle.players:
		if not member.is_alive() or member.is_summon:
			continue
		if battle.hat_aufladung(member):
			_plans[member] = {"kind": "aufladung"}  # bricht automatisch los
			continue
		var peer_id := _guest_peer_of(member)
		if peer_id >= 0:
			_awaiting_remote[member] = peer_id
		else:
			_pending_local.append(member)
	_refresh_all()
	_broadcast_state()
	# Mitkämpfende Gäste wählen parallel an ihrem eigenen Bildschirm.
	for member in _awaiting_remote:
		Net.send_to_guest(_awaiting_remote[member], "cmd_phase",
			{"you": member.display_name, "round": battle.round_number + 1})
	_broadcast_plans()
	_show_next_local()
	_kampf_hinweis()


## Peer-ID des steuernden Mitspielers — −1 = lokal gesteuert. Getrennte
## Gäste fallen automatisch an den Host zurück (ihr Held kämpft weiter).
func _guest_peer_of(member: Combatant) -> int:
	if member.has_meta(&"guest_peer"):
		var peer_id := int(member.get_meta(&"guest_peer"))
		if peer_id in _coop_fighters and peer_id in Net.guest_ids():
			return peer_id
	return -1


func _show_next_local() -> void:
	if battle.is_over or _resolving:
		return
	if not _pending_local.is_empty():
		if _auftritt_laeuft:
			return  # das Menü öffnet _auftritt_beenden
		Sfx.play(&"zug")
		_show_actions(_pending_local[0])
		return
	_active = null
	if not _awaiting_remote.is_empty():
		_show_waiting_panel()
		return
	_resolve_round()


## Lokale Wahl steht: Plan merken, weiter zum nächsten Helden.
func _set_plan(member: Combatant, plan: Dictionary) -> void:
	_clear_actions()
	_set_enemy_buttons_enabled(false)
	_clear_target_previews()
	_plans[member] = plan
	_zeiger_merken(member, plan)
	_pending_local.erase(member)
	_local_done.append(member)
	_broadcast_plans()
	_refresh_all()
	_show_next_local()


## In der Kommandophase wird nichts sofort ausgeführt — nur geplant.
func _plan_action(skill: Skill, target: Combatant) -> void:
	if skill == null:
		_set_plan(_active, {"kind": "attack", "target": target})
	else:
		_set_plan(_active, {"kind": "skill", "skill": skill, "target": target})


## „Befehl ändern“: der zuletzt gewählte lokale Held entscheidet neu.
func _undo_last_plan() -> void:
	if _local_done.is_empty() or _resolving:
		return
	var member: Combatant = _local_done.pop_back()
	_plans.erase(member)
	_pending_local.push_front(member)
	_broadcast_plans()
	_refresh_all()
	_show_next_local()


func _show_waiting_panel() -> void:
	_clear_actions()
	var names: Array[String] = []
	for member in _awaiting_remote:
		names.append(member.display_name)
	var head := Label.new()
	head.text = Loc.pick("Warte auf: %s …", "Waiting for: %s …") % ", ".join(names)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_action_box.add_child(head)
	# Reagiert ein Mitspieler nicht (anderes Menü, abwesend), kann der Host
	# für ihn verteidigen lassen — der Kampf hängt nie (Prüfung 2026-11-09).
	var erster: Button = null
	for member in _awaiting_remote.keys():
		var stellvertretend := Button.new()
		stellvertretend.text = Loc.pick("%s verteidigt", "%s defends") % member.display_name
		stellvertretend.pressed.connect(_fuer_gast_verteidigen.bind(member))
		_action_box.add_child(stellvertretend)
		if erster == null:
			erster = stellvertretend
	if not _local_done.is_empty():
		var undo := Button.new()
		undo.text = Loc.pick("« Befehl ändern", "« Change command")
		undo.set_meta(&"zurueck", true)
		BefehlsFenster.befehl(undo, "zurueck")
		undo.pressed.connect(_undo_last_plan)
		_action_box.add_child(undo)
	if erster != null:
		erster.grab_focus.call_deferred()


## Host übernimmt für einen Mitspieler, der nicht wählt: er verteidigt.
func _fuer_gast_verteidigen(member: Combatant) -> void:
	if not _awaiting_remote.has(member):
		return
	_awaiting_remote.erase(member)
	_plans[member] = {"kind": "defend"}
	_broadcast_plans()
	_refresh_all()
	if not _resolving and _active == null and not battle.is_over:
		_show_next_local()


## Alle Befehle stehen » die Runde läuft in Temporeihenfolge ab.
func _resolve_round() -> void:
	_resolving = true
	_auftritt_beenden()  # Co-op: Die Runde kann beginnen, bevor der Host ihn beendet
	# Der Druck, der den letzten Befehl bestätigt hat, kürzt noch nichts ab.
	_weiter_gedrueckt = false
	_weiter_gehalten = false
	_clear_actions()
	_flucht_pruefen()
	_plaene_anmelden()
	var head := Label.new()
	head.text = Loc.pick("Die Runde läuft …", "The round plays out …")
	head.modulate = UiTheme.HALB
	_action_box.add_child(head)
	# Die gehaltene Bestätigen-Taste überspringt die Lesepausen (_pause) — nicht
	# mit mitkämpfenden Gästen. Zählt erst nach einem frischen Druck: Ein seit der
	# Befehlsbestätigung gehaltenes E nicht (_resolve_round, _input).
	if _pause_abkuerzbar():
		var halten := Label.new()
		halten.text = Loc.pick("%s drücken und halten: Ablauf beschleunigen", "Press and hold %s: speed up") \
			% Settings.key_name(&"interact")
		halten.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
		halten.modulate = UiTheme.BLASS
		halten.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_action_box.add_child(halten)
	var erster_zug := true
	while not battle.is_over:
		# Zugbeginn verarbeitet DoT-Ticks/Regeneration — die Zahlen sollen
		# genauso sichtbar aufsteigen wie Treffer.
		var tick_snapshot := _snapshot_hp()
		_fx_puffer.clear()
		# Nur der erste Zug darf eine neue Runde beginnen; läuft die Runde
		# beim Überspringen leer, kommt danach die Befehlsphase.
		var actor := battle.next_turn(not erster_zug)
		erster_zug = false
		await _effekte_abspielen()
		if not is_inside_tree():
			break
		_animate_hp_changes(tick_snapshot)
		if actor == null:
			break
		_active = actor
		_refresh_all()
		_broadcast_state()
		await _pause(ACTION_DELAY)
		if not is_inside_tree() or battle.is_over:
			break
		var before := _snapshot_hp()
		_fx_puffer.clear()
		_pulse_sprite(actor)
		if actor.is_player and not actor.is_summon:
			_execute_plan(actor)
			_plans.erase(actor)  # erledigt — die Anzeige zeigt nur noch Offenes
		else:
			battle.ai_take_turn(actor)
		await _effekte_abspielen()
		if not is_inside_tree():
			break
		_animate_hp_changes(before)
		_refresh_all()
		_broadcast_state()
		_broadcast_plans()
		if battle.round_pending() and battle.regel == null:
			break  # Runde abgearbeitet » neue Kommandophase
		# Mit Boss-Regel läuft die Schleife noch einmal: next_turn(true) ruft ihr
		# Rundenende, dessen Effekte und Zahlen vor der Befehlsphase kommen.
	_active = null
	_letzter_zug_gezeigt = battle.is_over
	if battle.regel != null and is_inside_tree():
		# Stand nach dem Rundenende, auch wenn es den Kampf beendet hat.
		_refresh_all()
		_broadcast_state()
	if not battle.is_over:
		battle.runden_schutz_aufheben()
	if not battle.is_over and is_inside_tree():
		await _pause(ACTION_DELAY * 0.6)
		if is_inside_tree() and not battle.is_over:
			_begin_command_phase()


## Lesepause der Rundenauflösung. Ohne mitkämpfende Gäste kürzt die
## Bestätigen-Taste sie ab (mindestens ein Bild bleibt, damit der Wechsel zu
## sehen ist); die Effekte selbst laufen immer ganz.
func _pause(sekunden: float) -> void:
	_pausen["alle"] += 1
	var uhr := get_tree().create_timer(sekunden)
	while true:
		await get_tree().process_frame
		if not is_inside_tree() or uhr.time_left <= 0.0:
			break
		if not Input.is_action_pressed(&"ui_accept"):
			_weiter_gehalten = false
		if _pause_abkuerzbar() and (_weiter_gedrueckt or _weiter_gehalten):
			_pausen["gekuerzt"] += 1
			_bestaetigen_gesperrt_bis = Time.get_ticks_msec() + BESTAETIGEN_SPERRE_MS
			break
	_weiter_gedrueckt = false


## Mit mitkämpfenden Gästen bleibt jede Pause ganz: Sie lesen dieselbe Runde
## mit, der Host soll ihnen die Zeit nicht nehmen.
func _pause_abkuerzbar() -> bool:
	return _coop_fighters.is_empty()


## Bestätigen-Taste außerhalb der Menüs. Läuft vor der GUI und vor dem
## Fokus-Netz (das den Druck sonst für einen Knopf verbrauchen würde).
func _input(event: InputEvent) -> void:
	if _auftritt_laeuft:
		if KampfUi.auftritt_abbruch(event):
			get_viewport().set_input_as_handled()
			_auftritt_beenden()
		return
	if event.is_action_released(&"ui_accept"):
		_weiter_gehalten = false
		return
	if not event.is_action_pressed(&"ui_accept"):
		return
	# Kurz nach einer weggedrückten Pause bestätigt der Druck nichts — auch
	# nicht im Ergebnisfenster, das mitten in der Runde erscheint.
	if (battle.is_over or not _resolving) and Time.get_ticks_msec() < _bestaetigen_gesperrt_bis:
		get_viewport().set_input_as_handled()
		return
	if battle.is_over or not _resolving or not _pause_abkuerzbar():
		return
	# Liegt der Fokus auf einem bedienbaren Knopf (Hinweisfenster über der
	# laufenden Runde), gehört der Druck ihm.
	var besitzer := get_viewport().gui_get_focus_owner() as BaseButton
	if besitzer != null and not besitzer.disabled and not besitzer.is_queued_for_deletion():
		return
	_weiter_gedrueckt = true
	_weiter_gehalten = true
	get_viewport().set_input_as_handled()


## Abbrechen-Taste: löst in Untermenü und Zielwahl „Zurück“ aus, in der
## Befehlsebene „Befehl ändern“. Während der Runde und im Ergebnisfenster
## gibt es nichts abzubrechen.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel") or _resolving or battle.is_over:
		return
	var knopf := KampfUi.zurueck_knopf(_action_box)
	if knopf != null:
		get_viewport().set_input_as_handled()
		Sfx.play(&"zurueck")
		knopf.pressed.emit()


## Was der Kampf schon vor dem ersten Zug der Runde aus den Plänen braucht.
func _plaene_anmelden() -> void:
	for member in _plans:
		var plan: Dictionary = _plans[member]
		if String(plan.get("kind", "")) == "skill" and plan.get("skill") != null:
			var skill: Skill = plan["skill"]
			# Flinkheit/Wucht der geplanten Skills bestimmen den Platz in der Runde.
			battle.vorrang[member] = skill.zeit_vorrang()
			# Schutzwall, Deckung und Eiserne Abwehr stehen ab Rundenbeginn, auch
			# wenn der Beschützer langsam ist.
			battle.schutz_vormerken(member, skill, plan.get("target") as Combatant)


## Geplante Aktion ausführen — mit Ersatz, falls das Ziel inzwischen fiel.
func _execute_plan(actor: Combatant) -> void:
	# Aufgeladener Skill bricht los — der Zug gehört ihm.
	if battle.hat_aufladung(actor):
		battle.aufladung_ausloesen(actor)
		return
	var plan: Dictionary = _plans.get(actor, {"kind": "defend"})
	# Sonderregeln (Ausweglos, Versiegelte Taschen, Kampfrausch): gesperrte
	# Befehle (z. B. aus dem Koop oder der KI-Brücke) werden ersetzt.
	var gesperrt := befehl_gesperrt(String(plan.get("kind", "defend")))
	if not gesperrt.is_empty():
		_on_log(gesperrt)
		plan = {"kind": "focus"} if not befehl_gesperrt("defend").is_empty() else {"kind": "defend"}
	match String(plan.get("kind", "defend")):
		"attack":
			var target := _valid_enemy_target(plan.get("target"))
			if target != null:
				battle.basic_attack(actor, target)
		"skill":
			var skill: Skill = plan.get("skill")
			var target: Combatant = plan.get("target")
			if skill.get_form() == Enums.SkillForm.ALLY:
				# Nur Verbündete (Schutz auch gegen veraltete Koop-Daten).
				if target == null or not target.is_alive() or not target.is_player \
						or not battle.players.has(target):
					target = actor
			elif skill.get_form() == Enums.SkillForm.SINGLE:
				target = _valid_enemy_target(target)
				if target == null:
					return
			if not battle.use_skill(actor, skill, target):
				# Zu wenig MP/falsche Waffe: Ersatz-Basisangriff statt Leerlauf.
				var fallback := _valid_enemy_target(null)
				if fallback != null:
					battle.basic_attack(actor, fallback)
		"item":
			var def: ConsumableDef = plan.get("def")
			var target: Combatant = plan.get("target")
			# Der Trank kommt aus dem Inventar des Helden, der dran ist.
			if def != null and target != null and actor.item_anzahl(def.id) > 0 \
					and _item_sperre(actor).is_empty() and battle.use_consumable(actor, def, target):
				actor.item_nehmen(def.id)
				# Gast-Held: Hier kämpft seine Kopie — der Gast zieht den Trank
				# bei sich ab, sobald er die Meldung bekommt.
				if actor.has_meta(&"guest_peer"):
					Net.send_to_guest(int(actor.get_meta(&"guest_peer")), "item_used", {"id": String(def.id)})
			else:
				_on_log(Loc.pick("%s findet kein gültiges Ziel mehr — der Zug verfällt.",
					"%s no longer has a valid target — the turn is lost.") % actor.display_name)
		"focus":
			if Sonderregeln.hat(_regel_karte(), Sonderregeln.KAMPFRAUSCH):
				Sonderregeln.rausch_konzentrieren(battle, actor)
			else:
				battle.concentrate(actor)
			Sfx.play(&"zauber")
		"flee":
			battle.attempt_flee(actor)
		_:
			battle.defend(actor)


## Warum der Held gerade kein Item nutzen kann ("" = er kann): leeres
## Inventar, oder sein Spieler ist getrennt. Die Items eines Gast-Helden
## liegen im Spielstand des Gasts — ohne Verbindung zöge sie dort niemand ab,
## und der Host hätte sie umsonst benutzt.
func _item_sperre(actor: Combatant) -> String:
	if actor.has_meta(&"guest_peer") and int(actor.get_meta(&"guest_peer")) not in Net.guest_ids():
		return Loc.pick("Spieler getrennt", "player disconnected")
	if actor.items_gruppiert().is_empty():
		return Loc.pick("Inventar leer", "inventory empty")
	return ""


## Karte der Ebene, auf der gekämpft wird (null im Menü-Testkampf).
func _regel_karte() -> DungeonCard:
	if _dungeon_context.is_empty():
		return null
	return GameState.current_run.get("card") as DungeonCard


## Sperrt eine Sonderregel diesen Befehl (Plan-Art)? "" = erlaubt.
## Auch für die KI-Brücke. Fliehen vor Bossen regelt Battle selbst.
func befehl_gesperrt(art: String) -> String:
	return Sonderregeln.befehl_gesperrt(_regel_karte(), art)


## Co-op: Geflohen wird nur gemeinsam — jeder Spieler (Host und jeder
## mitkämpfende Gast) muss in DIESEM Zug für einen seiner Helden „Fliehen“
## gewählt haben, dann zählt die normale Fluchtchance. Sonst wird aus jeder
## Flucht ein Verteidigen.
func _flucht_pruefen() -> void:
	if _coop_fighters.is_empty():
		return
	var spieler := {}  # Peer-ID (−1 = Host) » will fliehen?
	for member in _plans:
		if member.is_summon or not member.is_alive():
			continue
		var wer := _guest_peer_of(member)
		spieler[wer] = bool(spieler.get(wer, false)) \
			or String(_plans[member].get("kind", "")) == "flee"
	var wollen := spieler.values().count(true)
	if wollen == 0 or wollen == spieler.size():
		return
	for member in _plans:
		if String(_plans[member].get("kind", "")) == "flee":
			_plans[member] = {"kind": "defend"}
	_on_log(Loc.pick("Keine Flucht: Nicht alle Spieler haben in diesem Zug Fliehen gewählt.",
		"No escape: not every player chose Flee this turn."))
	_broadcast_plans()


## Das geplante Ziel, falls es noch lebt — sonst der erste lebende Gegner.
func _valid_enemy_target(planned: Variant) -> Combatant:
	# Noch im Kampf? Aufgelöste Beschwörungen haben HP, sind aber raus
	# (Spieltest 2026-10-22: Zug ging zweimal ins Leere).
	if planned is Combatant and planned.is_alive() and not planned.is_player \
			and battle.enemies.has(planned):
		return planned
	for enemy in battle.enemies:
		if enemy.is_alive():
			return enemy
	return null


## Anzeige der geplanten Aktion am Party-Panel (jeder sieht, was die
## anderen vorhaben — gerade im Co-op gewünscht).
func _plan_text(combatant: Combatant) -> String:
	if _plans.has(combatant):
		return "» " + _describe_plan(_plans[combatant])
	if _awaiting_remote.has(combatant) or combatant in _pending_local:
		return Loc.pick("» wählt …", "» choosing …")
	return ""


static func _describe_plan(plan: Dictionary) -> String:
	match String(plan.get("kind", "")):
		"attack":
			var target: Variant = plan.get("target")
			var text := Loc.pick("Angriff", "Attack")
			if target is Combatant:
				text += " » %s" % target.display_name
			return text
		"skill":
			var skill: Skill = plan.get("skill")
			var target: Variant = plan.get("target")
			var text := skill.display_name
			if target is Combatant:
				text += " » %s" % target.display_name
			return text
		"aufladung":
			return Loc.pick("entfesselt den aufgeladenen Skill", "unleashes the charged skill")
		"defend":
			return Loc.pick("Verteidigen", "Defend")
		"focus":
			return Loc.pick("Konzentrieren", "Focus")
		"item":
			var def: ConsumableDef = plan.get("def")
			var target: Variant = plan.get("target")
			var text: String = def.display_name if def != null else "Item"
			if target is Combatant:
				text += " » %s" % target.display_name
			return text
		"flee":
			return Loc.pick("Fliehen", "Flee")
	return "?"


# --- Co-op: Kampf-Sync mit mitkämpfenden Gästen -------------------------------
# Der Host bleibt Autorität: Gäste schicken nur ihre Aktionswahl ("cmd_pick"),
# zurück fließen Zustand ("bstate"), Pläne ("cmd_update") und Log ("blog").

func _assign_net_id(combatant: Combatant) -> void:
	if not _net_ids.has(combatant):
		_net_ids[combatant] = _next_net_id
		_next_net_id += 1


func _combatant_by_id(id: int) -> Combatant:
	for combatant in _net_ids:
		if int(_net_ids[combatant]) == id:
			return combatant
	return null


func _send_fighters(type: String, data: Dictionary) -> void:
	if Net.role != Net.Role.HOST:
		return
	for peer_id in _coop_fighters:
		Net.send_to_guest(peer_id, type, data)


func _broadcast_state() -> void:
	if _coop_fighters.is_empty():
		return
	var units: Array = []
	for combatant in battle.players:
		units.append(_unit_data(combatant, "p"))
	for combatant in battle.enemies:
		units.append(_unit_data(combatant, "e"))
	# Zugreihenfolge für die Gast-Zugleiste: aktueller Kämpfer + die nächsten.
	var order: Array = []
	var active_id := -1
	if _resolving and _active != null and _active.is_alive():
		active_id = int(_net_ids.get(_active, -1))
	for combatant in zugfolge():
		order.append(int(_net_ids.get(combatant, -1)))
	_send_fighters("bstate", {"round": battle.round_number, "units": units,
		"order": order, "active": active_id, "bilanz": _bilanz()})


## Zahlen dieses Bosskampfs fürs Niederlagen-Fenster (KampfUi.bilanz_zeile),
## ohne Boss leer.
func _bilanz() -> Dictionary:
	return battle.bilanz if battle.has_boss() else {}


func _unit_data(combatant: Combatant, side: String) -> Dictionary:
	var status_names: Array = []
	for entry in combatant.statuses:
		status_names.append(Battle.status_label(entry, combatant))
	return {"id": int(_net_ids.get(combatant, -1)), "side": side,
		"name": combatant.display_name, "hp": combatant.hp, "maxhp": combatant.max_hp,
		"mp": combatant.mp, "maxmp": combatant.max_mp, "alive": combatant.is_alive(),
		# Wandel „Abwechslung“: Index des zuletzt gewirkten Skills (-1 = keiner), damit der
		# Gast dieselben MP-Kosten rechnet wie der Host.
		"wl": Wandel.gedaechtnis_index(combatant) if combatant.is_player else -1,
		"tile": combatant.portrait_tile, "arch": String(combatant.archetype_id),
		"boss": combatant.is_boss, "st": status_names,
		"scale": combatant.sprite_scale,
		# 3D-Figur beim Gast: Ausrüstung (Helden), Rang/Glanz (Gegner), Beschwörung.
		"aus": FigurenBau.ausruestung_von(combatant) if combatant.is_player else {},
		"rang": String(combatant.get_meta(&"rang", "")),
		"gulden": bool(combatant.get_meta(&"gulden", false)),
		"sonder": String(combatant.get_meta(&"sonder", "")),
		"figur": String(combatant.get_meta(&"figur", "")),
		# Varianten-/Element-Akzent der Figur (reine Anzeige, STIL-3D.md 9).
		"var": String(combatant.get_meta(&"variante", "")),
		"el": int(combatant.get_meta(&"element_schicht", Enums.Element.NONE)),
		"sw": [] if combatant.is_player else KampfUi.element_wissen(combatant),
		"wk": "" if combatant.is_player else combatant.wissens_schluessel(),
		"sid": combatant.statuses.map(func(entry: Dictionary) -> int: return int(entry["status"])),
		"sh": int(combatant.get_status(Enums.Status.SHIELD).get("potency", 0)),
		# Standfestigkeit (nur Bosse, sonst stand_max 0).
		"stand": _stand_jetzt(combatant), "stand_max": combatant.stand_max,
		"taumelt": _taumelt_jetzt(combatant), "taumel_faktor": _taumel_faktor_jetzt(combatant),
		# Große Bosse: ID (auch am zweiten Körper), Gestalt und Regelzustand.
		# Dazu Aufladen und Abwehr.
		# Nur Kennungen und Zahlen: Den Text baut der Gast in seiner Sprache.
		"gboss": String(_grosser_boss_von(combatant)), "bfig": String(combatant.boss_figur),
		"regel": KampfUi.regel_lesen(_regel_jetzt(combatant)), "laedt": combatant.charge_active,
		"abwehr": {} if combatant.is_player else abwehr_zahlen(combatant),
		# Platz neben einem großen Boss (KampfUi.gegner_einreihen), 0 = keiner.
		"seite": _seite_von(combatant)}


func _seite_von(combatant: Combatant) -> int:
	var panel: Variant = _enemy_buttons.get(combatant)
	return int((panel as Control).get_meta(&"seite", 0)) if is_instance_valid(panel) else 0


func _broadcast_plans() -> void:
	if _coop_fighters.is_empty():
		return
	var plans: Array = []
	for member in battle.players:
		if member.is_summon:
			continue
		plans.append({"id": int(_net_ids.get(member, -1)), "text": _plan_text(member)})
	_send_fighters("cmd_update", {"plans": plans})


## Nachrichten der mitkämpfenden Gäste (Szenen-Handshake + Aktionswahl).
func _on_net_message(peer_id: int, type: String, data: Dictionary) -> void:
	if peer_id not in _coop_fighters:
		return
	match type:
		"cmd_ready":
			# Der Gast steht jetzt in seiner Kampfansicht: Zustand nachliefern
			# (Nachrichten vor seinem Szenenwechsel gingen ins Leere).
			_broadcast_state()
			_broadcast_plans()
			var hero := Net.guest_hero(peer_id)
			if hero != null and _awaiting_remote.has(hero):
				Net.send_to_guest(peer_id, "cmd_phase",
					{"you": hero.display_name, "round": battle.round_number + 1})
		"cmd_pick":
			var hero := Net.guest_hero(peer_id)
			if hero == null or not _awaiting_remote.has(hero):
				return
			_awaiting_remote.erase(hero)
			_plans[hero] = _plan_from_net(hero, data)
			_broadcast_plans()
			_refresh_all()
			# Wählt der Host selbst noch, startet _show_next_local die Runde
			# später — stand schon das Warten-Panel, geht es jetzt los.
			if _pending_local.is_empty() and _awaiting_remote.is_empty() \
					and not _resolving and _active == null:
				_show_next_local()
		"cmd_vorschau":
			# Der Gast wählt ein Ziel und fragt nach der Schadensvorschau.
			var hero := Net.guest_hero(peer_id)
			if hero != null and _awaiting_remote.has(hero):
				var paket := _vorschau_paket(hero, int(data.get("skill", -2)))
				if not paket.is_empty():
					Net.send_to_guest(peer_id, "vorschau", paket)
		"cmd_swap":
			# Freie Aktion: Waffenset des Gast-Helden wechseln.
			var hero := Net.guest_hero(peer_id)
			if hero != null and hero.has_second_weapon_set():
				hero.swap_weapon_set()
				_on_log(Loc.pick("%s wechselt das Waffenset.", "%s swaps weapon sets.")
					% hero.display_name)
				_broadcast_state()


## Gast-Wahl in einen Plan übersetzen — mit Validierung, der Host bleibt
## Autorität (ungültige Wahl » Verteidigen).
func _plan_from_net(hero: Combatant, data: Dictionary) -> Dictionary:
	var target_id := int(data.get("target", -1))
	var target := _combatant_by_id(target_id)
	match String(data.get("kind", "")):
		"attack":
			# Ziel streng prüfen (kein stiller Ersatz, keine eigene Seite).
			var fehler := battle.ziel_fehler("gegner", target, target_id)
			if not fehler.is_empty():
				return {"kind": "defend", "fehler": fehler}
			return {"kind": "attack", "target": target}
		"skill":
			var index := int(data.get("skill", -1))
			if index < 0 or index >= mini(hero.skills.size(), hero.skill_slots()):
				return {"kind": "defend"}
			var skill: Skill = hero.skills[index]
			if not skill.is_valid(hero):
				return {"kind": "defend"}
			var fehler := battle.ziel_fehler(Battle.ziel_seite(skill), target, target_id)
			if not fehler.is_empty():
				return {"kind": "defend", "fehler": fehler}
			return {"kind": "skill", "skill": skill, "target": target}
		"focus":
			return {"kind": "focus"}
		"flee":
			return {"kind": "flee"}
		"item":
			var def := ConsumableLibrary.get_def(StringName(String(data.get("item", ""))))
			if def == null:
				return {"kind": "defend"}
			# Nur aus dem eigenen Inventar (beim Gast: der Stand seines letzten Abgleichs).
			if hero.item_anzahl(def.id) <= 0 or not _item_sperre(hero).is_empty():
				return {"kind": "defend", "fehler": Loc.pick("%s trägt kein Item „%s“.",
					"%s does not carry the item '%s'.") % [hero.display_name, def.display_name]}
			var fehler := battle.ziel_fehler("verbuendeter", target, target_id)
			if not fehler.is_empty() or not target.is_player:
				return {"kind": "defend", "fehler": fehler if not fehler.is_empty()
					else Loc.pick("Ziel ist kein Verbündeter.", "Target is not an ally.")}
			return {"kind": "item", "def": def, "target": target}
	return {"kind": "defend"}


## Mitspieler getrennt: sein Held fällt an den Host zurück (nächste Runde);
## läuft gerade seine Wahl, wird sie durch Verteidigen ersetzt.
func _on_guest_left(_guest_name: String) -> void:
	for member in _awaiting_remote.keys():
		if int(_awaiting_remote[member]) not in Net.guest_ids():
			_awaiting_remote.erase(member)
			_plans[member] = {"kind": "defend"}
	_broadcast_plans()
	_refresh_all()
	if not _resolving and _active == null and not battle.is_over:
		_show_next_local()


# --- Aktionsmenü ------------------------------------------------------------

func _show_actions(actor: Combatant) -> void:
	_active = actor
	_clear_actions()
	for combatant in _panels:
		if _panels[combatant].has("plan"):
			KampfUi.aktiv_setzen(_panels[combatant]["root"], combatant == actor)

	var head := Label.new()
	head.text = Loc.pick("Befehl für %s", "Command for %s") % actor.display_name
	_action_box.add_child(head)

	# Befehl (Plan-Art) » Knopf, für den Startfokus aus dem Zeiger-Gedächtnis.
	var knoepfe := {}
	var attack := Button.new()
	attack.text = Loc.pick("Angriff", "Attack")
	BefehlsFenster.befehl(attack, "angriff")
	attack.pressed.connect(_begin_target_selection.bind(null))
	_action_box.add_child(attack)
	knoepfe["attack"] = attack

	# Skills in einem eigenen Untermenü statt direkt in den Aktionen —
	# bei vielen gebauten Skills bleibt das Menü übersichtlich.
	var skill_count := 0
	for skill: Skill in actor.skills.slice(0, actor.skill_slots()):
		if not skill.get_sources().is_empty():
			skill_count += 1
	if skill_count > 0:
		var skills_button := Button.new()
		skills_button.text = Loc.pick("Skills (%d) »", "Skills (%d) »") % skill_count
		BefehlsFenster.befehl(skills_button, "skill")
		skills_button.pressed.connect(_show_skill_menu)
		_action_box.add_child(skills_button)
		knoepfe["skill"] = skills_button

	# Sonderregeln: gesperrte Befehle fehlen im Menü (wie Fliehen vor Bossen).
	if befehl_gesperrt("defend").is_empty():
		var defend := Button.new()
		defend.text = Loc.pick("Verteidigen", "Defend")
		BefehlsFenster.befehl(defend, "verteidigen")
		defend.tooltip_text = KampfUi.verteidigen_tooltip(_active)
		defend.pressed.connect(func() -> void:
			_set_plan(_active, {"kind": "defend"}))
		_action_box.add_child(defend)
		knoepfe["defend"] = defend

	var focus := Button.new()
	focus.text = Loc.pick("Konzentrieren", "Focus")
	BefehlsFenster.befehl(focus, "konzentrieren")
	focus.tooltip_text = Loc.pick(
		"Opfert den Zug: nächster Angriff +%d%% Schaden (stapelbar bis +%d%%).",
		"Sacrifices the turn: next attack +%d%% damage (stacks up to +%d%%).") \
		% [Battle.FOCUS_STEP, Battle.FOCUS_MAX]
	if Sonderregeln.hat(_regel_karte(), Sonderregeln.KAMPFRAUSCH):
		focus.tooltip_text = Loc.pick(
			"Opfert den Zug: nächster Angriff +%d%% Schaden (stapelbar bis +%d%%, Kampfrausch).",
			"Sacrifices the turn: next attack +%d%% damage (stacks up to +%d%%, battle frenzy).") \
			% [Sonderregeln.RAUSCH_SCHRITT, Sonderregeln.RAUSCH_MAX]
	focus.tooltip_text += " " + Battle.fokus_regel()
	focus.pressed.connect(func() -> void:
		_set_plan(_active, {"kind": "focus"}))
	_action_box.add_child(focus)
	knoepfe["focus"] = focus

	# Items: nur was dieser Held selbst trägt. Ein leeres Inventar sperrt den
	# Befehl; der Knopf nennt den Grund (gesperrt ist er per Tastatur nicht
	# erreichbar, ein Tooltip bliebe ungesehen).
	if befehl_gesperrt("item").is_empty():
		var item_button := Button.new()
		item_button.text = "Item"
		BefehlsFenster.befehl(item_button, "item")
		var sperre := _item_sperre(actor)
		if not sperre.is_empty():
			item_button.text = "Item (%s)" % sperre
			item_button.disabled = true
		item_button.pressed.connect(_show_item_menu)
		_action_box.add_child(item_button)
		knoepfe["item"] = item_button

	# Waffenset wechseln: FREIE Aktion — Skills/Vorschau passen sich an.
	if actor.has_second_weapon_set():
		var set_swap := Button.new()
		var other_weapon: ItemInstance = actor.weapon_set_b.get(Enums.EquipSlot.WEAPON)
		set_swap.text = Loc.pick("Waffenset » %s", "Weapon set » %s") \
			% (other_weapon.get_display_name() if other_weapon != null else Loc.pick("(leer)", "(empty)"))
		set_swap.tooltip_text = Loc.pick("Freie Aktion: Haupt-/Nebenhand tauschen — deckt andere Gegner-Schwächen ab.",
			"Free action: swap main/off hand — covers different enemy weaknesses.")
		BefehlsFenster.befehl(set_swap, "waffe")
		set_swap.pressed.connect(func() -> void:
			actor.swap_weapon_set()
			Sfx.play(&"bestaetigen")
			_on_log(Loc.pick("%s wechselt das Waffenset.", "%s swaps weapon sets.") % actor.display_name)
			_refresh_all()
			_show_actions(actor))
		_action_box.add_child(set_swap)

	# Fliehen — vor Bossen gibt es kein Entkommen (Button fehlt komplett),
	# ebenso unter der Sonderregel Ausweglos.
	if not battle.has_boss() and befehl_gesperrt("flee").is_empty():
		var flee_button := Button.new()
		flee_button.text = Loc.pick("Fliehen", "Flee")
		BefehlsFenster.befehl(flee_button, "fliehen")
		flee_button.tooltip_text = Loc.pick(
			"Fluchtchance aus dem Geschick-Vergleich (Party vs. Gegner).\nMisslingt die Flucht, ist der Zug verbraucht.",
			"Escape chance from the agility comparison (party vs. enemies).\nA failed attempt spends the turn.")
		flee_button.pressed.connect(_on_flee_pressed)
		_action_box.add_child(flee_button)
		knoepfe["flee"] = flee_button

	# „Befehl ändern“: die Wahl des vorherigen Helden zurücknehmen.
	if not _local_done.is_empty():
		var undo := Button.new()
		undo.text = Loc.pick("« Befehl ändern", "« Change command")
		undo.set_meta(&"zurueck", true)
		BefehlsFenster.befehl(undo, "zurueck")
		undo.pressed.connect(_undo_last_plan)
		_action_box.add_child(undo)

	# Tastatur: sofort bedienbar — auf dem zuletzt gewählten Befehl, sonst „Angriff“.
	KampfUi.start_fokus([knoepfe.get(_gemerkter_befehl(actor)), attack])


## Zeiger-Gedächtnis füllen: Was der Held zuletzt gewählt hat, ist beim
## nächsten Mal vorgewählt (Befehl, Skill, Ziel je Seite, Item).
func _zeiger_merken(member: Combatant, plan: Dictionary) -> void:
	var zeiger: Dictionary = _zeiger.get_or_add(member, {})
	zeiger["befehl"] = String(plan.get("kind", ""))
	if plan.get("skill") != null:
		zeiger["skill"] = plan["skill"]
	if plan.get("def") != null:
		zeiger["item"] = (plan["def"] as ConsumableDef).id
	var ziel := plan.get("target") as Combatant
	if ziel != null:
		zeiger["verbuendeter" if ziel.is_player else "gegner"] = ziel


## Gemerkter Wert des Helden am Zug ("skill", "gegner", "verbuendeter",
## "item") — null, wenn nichts gemerkt ist oder „Zeiger merken“ aus ist.
func _gemerkt(schluessel: String) -> Variant:
	if not Settings.zeiger_merken or _active == null:
		return null
	return _zeiger.get(_active, {}).get(schluessel)


## Befehl für den Startfokus der Befehlsebene. Ein gemerkter Skill oder Trank,
## der gerade nicht geht (MP, falsche Waffe, verstummt, aufgebraucht), führt
## zurück zu „Angriff“: Der Zeiger soll nie zu einer anderen Wahl führen als
## der letzten.
func _gemerkter_befehl(actor: Combatant) -> String:
	if not Settings.zeiger_merken:
		return ""
	var zeiger: Dictionary = _zeiger.get(actor, {})
	var befehl := String(zeiger.get("befehl", ""))
	if befehl == "skill" and not _skill_waehlbar(actor, zeiger.get("skill")):
		return ""
	if befehl == "item" and actor.item_anzahl(zeiger.get("item", &"")) <= 0:
		return ""
	return befehl


## Steht der Skill in den freien Slots und wäre sein Knopf im Skill-Menü
## bedienbar? Gleiche Prüfung wie dort (KampfUi.skill_knopf), dazu Schweigen.
func _skill_waehlbar(actor: Combatant, skill: Variant) -> bool:
	if not (skill is Skill) or not actor.skills.slice(0, actor.skill_slots()).has(skill) \
			or (skill as Skill).get_sources().is_empty() or _zauber_verstummt(actor, skill):
		return false
	var knopf := KampfUi.skill_knopf(skill, actor, actor.mp)
	var waehlbar := not knopf.disabled
	knopf.free()
	return waehlbar


## Ein verstummter Held zaubert nicht: Der Kampf lehnt den Zauber ab, aus dem
## Zug wird ein Basisangriff (Battle.use_skill, _execute_plan). Das Skill-Menü
## sperrt solche Zauber nicht — der Zeiger soll aber nicht von selbst auf
## einen führen.
func _zauber_verstummt(actor: Combatant, skill: Skill) -> bool:
	return actor.has_status(Enums.Status.SCHWEIGEN) and skill.has_source(Enums.SkillSource.SPELL)


## Skills-Untermenü: alle gebauten Skills der freigeschalteten Slots
## (+1 alle 5 Level) — Waffentechniken sind ohne passende Waffe gesperrt.
func _show_skill_menu() -> void:
	_clear_actions()
	var head := Label.new()
	head.text = Loc.pick("Skill wählen", "Choose a skill")
	_action_box.add_child(head)
	var first_enabled: Button = null
	var gemerkt: Button = null
	for skill: Skill in _active.skills.slice(0, _active.skill_slots()):
		if skill.get_sources().is_empty():
			continue  # leere Werkstatt-Slots tauchen im Kampf nicht auf
		var button := KampfUi.skill_knopf(skill, _active, _active.mp)
		button.pressed.connect(_on_skill_pressed.bind(skill))
		_action_box.add_child(button)
		if button.disabled:
			continue
		if first_enabled == null:
			first_enabled = button
		if skill == _gemerkt("skill") and not _zauber_verstummt(_active, skill):
			gemerkt = button
	var back := Button.new()
	back.text = Loc.pick("« Zurück", "« Back")
	back.set_meta(&"zurueck", true)
	BefehlsFenster.befehl(back, "zurueck")
	back.pressed.connect(func() -> void: _show_actions(_active))
	_action_box.add_child(back)
	KampfUi.start_fokus([gemerkt, first_enabled, back])


func _on_flee_pressed() -> void:
	# Flucht ist ein geplanter Befehl wie jeder andere: der Versuch passiert,
	# wenn der Held am Zug ist (misslingt er, ist der Zug verbraucht).
	_set_plan(_active, {"kind": "flee"})


## Erfolgreiche Flucht: kein Sieg, keine Niederlage — zurück in den Dungeon,
## der Gegner bleibt stehen (kurze Schonfrist, damit er nicht sofort wieder
## zuschnappt).
func _exit_tree() -> void:
	GameState.stand_vor_kampf = {}
	GameState.kampf_abschluss = Callable()
	Settings.kampf_tempo_anwenden(false)
	for held in GameState.party:
		held.kosten_mult = 1.0


## Klang nach der Sieges-Fanfare (sonst geht er darin unter); nach einem
## Boss beginnt sie erst mit dem Ergebnisfenster.
func _klang_spaeter(name: StringName, sekunden: float) -> void:
	get_tree().create_timer(sekunden + _ergebnis_verzug).timeout.connect(Sfx.play.bind(name))


func _on_battle_fled() -> void:
	_clear_actions()
	Sfx.play(&"flucht")
	var diebesgold := _diebesgold_abziehen()
	if diebesgold > 0:
		_on_log(Loc.pick("Gestohlen: %d Gold", "Stolen: %d gold") % diebesgold)
	if Net.role == Net.Role.HOST and not _dungeon_context.is_empty():
		Net.broadcast("battle_ended", {"victory": false, "fled": true})
	if not _dungeon_context.is_empty():
		GameState.flee_grace_enemy = int(_dungeon_context.get("enemy_id", -1))
		GameState.flee_grace_bis_ms = Time.get_ticks_msec() + GameState.FLUCHT_SCHONFRIST_MS
		Blende.zu(DUNGEON_SCENE, Blende.Art.ORT)
	else:
		Blende.zu(MAIN_SCENE, Blende.Art.ORT)


## Item-Menü: Trank aus dem Inventar des Helden wählen, der dran ist »
## Party-Mitglied als Ziel wählen » Zug verbraucht.
func _show_item_menu() -> void:
	_clear_actions()
	var gruppen := _active.items_gruppiert()
	var head := Label.new()
	head.text = Loc.pick("Item wählen", "Choose an item")
	if gruppen.is_empty():
		head.text = Loc.pick("Inventar von %s ist leer.", "%s's inventory is empty.") % _active.display_name
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_action_box.add_child(head)
	var first: Button = null
	var gemerkt: Button = null
	for gruppe in gruppen:
		var def: ConsumableDef = gruppe[0]
		var id := def.id
		var button := Button.new()
		button.text = "%s (×%d)" % [def.display_name, int(gruppe[1])]
		button.tooltip_text = def.description
		if _studio != null and is_instance_valid(_studio):
			button.icon = VorratIcons.trank(_studio, id)
			button.texture_filter = UiHolz.ICON_FILTER_KNOPF
			button.add_theme_constant_override("icon_max_width", 26)
		button.pressed.connect(_show_item_targets.bind(def))
		_action_box.add_child(button)
		if first == null:
			first = button
		if id == _gemerkt("item"):
			gemerkt = button
	var back := Button.new()
	back.text = Loc.pick("Zurück", "Back")
	back.set_meta(&"zurueck", true)
	BefehlsFenster.befehl(back, "zurueck")
	back.pressed.connect(func() -> void: _show_actions(_active))
	_action_box.add_child(back)
	KampfUi.start_fokus([gemerkt, first, back])


func _show_item_targets(def: ConsumableDef) -> void:
	_clear_actions()
	var head := Label.new()
	head.text = Loc.pick("%s auf wen?", "%s on whom?") % def.display_name
	_action_box.add_child(head)
	var needs_dead := def.effect == Enums.ConsumableEffect.REVIVE
	var first: Button = null
	var gemerkt: Button = null
	for member in battle.players:
		if needs_dead and member.is_summon:
			continue  # gefallene Beschwörungen kommen nicht zurück
		if member.is_alive() == needs_dead:
			continue
		var button := Button.new()
		button.text = "%s (%d/%d HP)" % [member.display_name, member.hp, member.max_hp]
		button.pressed.connect(_use_item_on.bind(def, member))
		_action_box.add_child(button)
		if first == null:
			first = button
		if member == _gemerkt("verbuendeter"):
			gemerkt = button
	var back := Button.new()
	back.text = Loc.pick("Zurück", "Back")
	back.set_meta(&"zurueck", true)
	BefehlsFenster.befehl(back, "zurueck")
	back.pressed.connect(_show_item_menu)
	_action_box.add_child(back)
	KampfUi.start_fokus([gemerkt, first, back])


func _use_item_on(def: ConsumableDef, target: Combatant) -> void:
	_set_plan(_active, {"kind": "item", "def": def, "target": target})


func _on_skill_pressed(skill: Skill) -> void:
	match skill.get_form():
		Enums.SkillForm.SINGLE:
			_begin_target_selection(skill)   # ein Gegner
		Enums.SkillForm.ALLY:
			_begin_ally_selection(skill)     # ein Verbündeter
		_:
			_plan_action(skill, null)        # Fläche/Aura/Selbst: kein Ziel nötig


## Zielauswahl auf einen Verbündeten (Form „Verbündeter") — Buttons im Aktionsmenü.
func _begin_ally_selection(skill: Skill) -> void:
	_clear_actions()
	var head := Label.new()
	head.text = Loc.pick("Verbündeten wählen …", "Choose an ally …")
	_action_box.add_child(head)
	var first: Button = null
	var gemerkt: Button = null
	for member in battle.players:
		if not member.is_alive():
			continue
		var button := Button.new()
		button.text = "%s (%d/%d HP)" % [member.display_name, member.hp, member.max_hp]
		button.pressed.connect(_plan_action.bind(skill, member))
		_action_box.add_child(button)
		if first == null:
			first = button
		if member == _gemerkt("verbuendeter"):
			gemerkt = button
	var cancel := Button.new()
	cancel.text = Loc.pick("Zurück", "Back")
	cancel.set_meta(&"zurueck", true)
	BefehlsFenster.befehl(cancel, "zurueck")
	cancel.pressed.connect(func() -> void: _show_actions(_active))
	_action_box.add_child(cancel)
	KampfUi.start_fokus([gemerkt, first, cancel])


func _begin_target_selection(skill: Skill) -> void:
	_pending_skill = skill
	_selecting_target = true
	_clear_actions()

	var hint := Label.new()
	hint.text = Loc.pick("Ziel wählen …", "Choose a target …")
	_action_box.add_child(hint)

	var cancel := Button.new()
	cancel.text = Loc.pick("Zurück", "Back")
	cancel.set_meta(&"zurueck", true)
	BefehlsFenster.befehl(cancel, "zurueck")
	cancel.pressed.connect(func() -> void:
		_selecting_target = false
		_set_enemy_buttons_enabled(false)
		_clear_target_previews()
		_show_actions(_active))
	_action_box.add_child(cancel)

	_set_enemy_buttons_enabled(true)
	_show_target_previews()
	# Tastatur: das zuletzt gewählte Ziel fokussieren, sonst das erste lebende
	# von links (Pfeile wechseln, Enter wählt).
	var first: Button = null
	var gemerkt: Button = null
	for enemy in _gegner_von_links():
		if not enemy.is_alive():
			continue
		if first == null:
			first = _enemy_buttons[enemy]
		if enemy == _gemerkt("gegner"):
			gemerkt = _enemy_buttons[enemy]
	KampfUi.start_fokus([gemerkt, first, cancel])


## Gegner in der Reihenfolge ihrer Felder. battle.enemies kann anders sortiert
## sein: Dort steht ein großer Boss vorn, im Bild in der Mitte.
func _gegner_von_links() -> Array[Combatant]:
	var liste: Array[Combatant] = []
	liste.assign(_enemy_buttons.keys())
	liste.sort_custom(func(a: Combatant, b: Combatant) -> bool:
		return (_enemy_buttons[a] as Button).get_index() < (_enemy_buttons[b] as Button).get_index())
	return liste


func _on_enemy_clicked(enemy: Combatant) -> void:
	if not _selecting_target or not enemy.is_alive():
		return
	_selecting_target = false
	_ziel_zeigen()
	_clear_target_previews()
	_plan_action(_pending_skill, enemy)


## Schadensvorschau an allen lebenden Gegnern einblenden (Zielwahl-Phase).
func _show_target_previews() -> void:
	if _active == null:
		return
	for enemy in _enemy_buttons:
		if not enemy.is_alive() or not _panels.has(enemy):
			continue
		KampfUi.vorschau_zeigen(_panels[enemy], _estimate_action(_active, _pending_skill, enemy))


func _clear_target_previews() -> void:
	for combatant in _panels:
		KampfUi.vorschau_zeigen(_panels[combatant], {})


## Dieselbe Vorschau für die Zielwahl eines Gasts: alle lebenden Gegner für seinen
## Angriff (-1) oder den Skill in diesem Slot. {} = den gibt es nicht.
func _vorschau_paket(held: Combatant, index: int) -> Dictionary:
	var skill: Skill = null
	if index != -1:
		if index < 0 or index >= mini(held.skills.size(), held.skill_slots()) or not held.skills[index].is_valid(held):
			return {}
		skill = held.skills[index]
	var ziele: Array = []
	for gegner in battle.enemies:
		if gegner.is_alive():
			var daten := _estimate_action(held, skill, gegner)
			ziele.append({"id": int(_net_ids.get(gegner, -1)), "schaden": daten["schaden"],
				"teile": daten["teile"], "effective": daten["effective"]})
	return {"skill": index, "ziele": ziele}


## Schadensvorschau: dieselben Formeln wie der Kampf (via preview_mitigated),
## ohne Krit — daher "≈". effective = trifft eine Schwäche (Heilig vs. Untot,
## Zerschmettern von Eingefrorenen, Hinrichtung unter der HP-Schwelle).
## Liefert "schaden", "teile", "effective" und den fertigen "text"
## (KampfUi.vorschau_text).
func _estimate_action(actor: Combatant, skill: Skill, target: Combatant) -> Dictionary:
	var total := 0
	var teile: Array = []
	var effective := false

	if skill == null:
		# Basisangriff mit Waffen-Besonderheit (Axt ×2, Dolch zweimal …).
		if target.has_status(Enums.Status.FROZEN):
			effective = true
		var waffe := battle.vorschau_waffe(actor)
		var raw := float(Battle.BASIC_ATTACK_BASE + actor.stat(&"strength")
			+ actor.weapon_damage()) * actor.training_weapon_mult()
		total += roundi(battle.preview_mitigated(actor, target, raw, Enums.DamageAxis.PHYSICAL,
			actor.weapon_subtypes(), clampf(waffe["pierce"], 0.0, 0.9)) * waffe["faktor"])
	else:
		var form_block := skill.get_form_block()
		var power_mult := (form_block.power_multiplier if form_block != null else 1.0) \
			* skill.schaden_faktor()
		# Skill-Affixe der Ausrüstung (+% Schaden), wie im Kampf.
		if not Battle._is_friendly_form(skill.get_form()):
			power_mult *= 1.0 + actor.skill_bonus(skill, &"schaden") / 100.0
		if battle.flaechen_schirm(actor, skill) != null:
			power_mult *= GruppenRollen.SCHIRM_FAKTOR
		var hits := battle.vorschau_treffer(actor, skill, target)
		var pierce := 0.0
		for mod in skill.get_modifier_blocks():
			match mod.modifier:
				Enums.SkillModifier.OVERLOAD:
					power_mult *= 1.0 + mod.magnitude / 100.0
				Enums.SkillModifier.PIERCE_ARMOR:
					pierce = maxf(pierce, mod.magnitude / 100.0)
		var situation := battle.vorschau_situation(actor, skill, target)
		if situation > 1.0:
			effective = true
		var element_block := skill.get_element()
		# Element-Signatur wie im Kampf (Battle._skill_wirken): Offensivstab,
		# Meisterschaft „Erzmagier“, Element-Fokus.
		var signatur := 1.0
		if actor.weapon_family() == &"offensivstab":
			signatur += Combatant.STAB_SIGNATUR - 1.0
		if actor.meister(&"offensivstab"):
			signatur += Combatant.STAB_SIGNATUR - 1.0
		if skill.hat(Enums.SkillModifier.ELEMENT_FOKUS):
			signatur += 1.0
		# Skill-Affix „+% Stacks“ (Brand/Gift), wie im Kampf.
		var stack_bonus := actor.skill_bonus(skill, &"stacks")
		for source in skill.get_sources():
			if source.source == Enums.SkillSource.KOERPER:
				# Körper: stumpfer Körpertreffer aus Max-HP + Rüstung (wie im Kampf).
				var raw_k := (Battle.BASIC_ATTACK_BASE + actor.koerper_kraft() * source.scaling_per_point) \
					* power_mult * source.power_multiplier * situation
				total += roundi(battle.preview_mitigated(actor, target, raw_k, Enums.DamageAxis.PHYSICAL,
					[Enums.PhysicalSubtype.BLUNT], pierce) * hits)
				continue
			if source.source == Enums.SkillSource.WEAPON:
				if target.has_status(Enums.Status.FROZEN):
					effective = true
				var waffe := battle.vorschau_waffe(actor, skill.hat(Enums.SkillModifier.KEIN_ERSCHOEPFT))
				var raw := (Battle.BASIC_ATTACK_BASE + actor.weapon_damage()
					+ actor.stat(&"strength") * source.scaling_per_point) \
					* power_mult * source.power_multiplier * situation \
					* actor.training_weapon_mult()
				var weapon_pierce := clampf(pierce + waffe["pierce"], 0.0, 0.9)
				total += roundi(battle.preview_mitigated(actor, target, raw,
					Enums.DamageAxis.PHYSICAL, actor.weapon_subtypes(), weapon_pierce) \
					* waffe["faktor"] * hits)
				var riders := actor.element_riders()
				for rider_element in riders:
					var rider_block := BlockLibrary.element_block(rider_element)
					if rider_block != null:
						var part := _estimate_element(actor, target,
							riders[rider_element] * power_mult, rider_block, pierce, signatur, stack_bonus)
						total += roundi(part["damage"] * hits)
						teile.append_array(_vorschau_teile(part, hits))
						effective = effective or part["effective"]
				# Element-Baustein auf Waffennutzung ("Flammenklinge"): halber
				# Rohschaden als Element obendrauf (gleiche Formel wie im Kampf).
				if element_block != null:
					var element_part := _estimate_element(actor, target,
						raw * 0.5, element_block, pierce, signatur, stack_bonus)
					total += roundi(element_part["damage"] * hits)
					teile.append_array(_vorschau_teile(element_part, hits))
					effective = effective or element_part["effective"]
			else:
				var raw := (actor.spell_damage()
					+ actor.stat(&"intelligence") * source.scaling_per_point) \
					* power_mult * source.power_multiplier * situation \
					* actor.training_spell_mult()
				if element_block != null:
					var part := _estimate_element(actor, target, raw, element_block, pierce, signatur, stack_bonus)
					total += roundi(part["damage"] * hits)
					teile.append_array(_vorschau_teile(part, hits))
					effective = effective or part["effective"]
				else:
					total += roundi(battle.preview_mitigated(actor, target, raw,
						Enums.DamageAxis.MAGICAL, [], pierce) * hits)

	var daten := {"schaden": total, "teile": teile, "effective": effective}
	daten["text"] = KampfUi.vorschau_text(daten)
	return daten


## Nebenwirkungen eines Element-Anteils für KampfUi.vorschau_text: [Art, Zahl].
func _vorschau_teile(anteil: Dictionary, treffer: float) -> Array:
	var teile: Array = []
	if anteil["stacks"] > 0:
		teile.append([anteil["kind"], roundi(anteil["stacks"] * treffer)])
	if anteil["notiz"] != "":
		teile.append([anteil["notiz"], Battle.NASS_EIS_FAKTOR if anteil["notiz"] == "einfrieren" else 0])
	return teile


## Element-Anteil der Vorschau: Feuer und Gift liefern Direktschaden und
## Stacks, der Rest Direktschaden. Erde rechnet gegen Rüstung als Stumpf.
## "notiz": was der Treffer sonst bewirkt — Wasser nennt „Durchnässt“, auf
## durchnässte Ziele steht der Bonus von Eis und Erde (Blitz zeigt ihn im
## Schaden, Feuer in den halbierten Stacks). "kind" und "notiz" sind
## Kennungen, die Texte dazu stehen in KampfUi.vorschau_text.
## Gleiche Faktoren wie Battle._apply_elemental_hit: Resistenz, Schwäche des
## Grundtyps, Element-Buffs, Signatur, Eis-/Blitz-Faktor (Prüfung 2026-11-09).
## Stacks rechnen wie im Kampf OHNE Konzentration, Stärken/Schwächen, Fluch
## und Markiert — die wirken nur auf direkte Treffer (preview_mitigated).
func _estimate_element(actor: Combatant, target: Combatant, raw: float,
		element_block: ElementBlock, pierce: float, signatur := 1.0, stack_bonus := 0.0) -> Dictionary:
	var resist := target.element_resist(element_block.element)
	if resist > 0:
		raw = maxf(1.0, raw * (1.0 - resist / 100.0 * (1.0 - pierce)))
	var faktor := target.element_faktor(element_block.element)
	raw *= faktor * target.element_status_faktor(element_block.element)
	var schwaeche := faktor > 1.0
	var nass := target.has_status(Enums.Status.DURCHNAESST)
	var notiz := ""
	match element_block.element:
		Enums.Element.FIRE, Enums.Element.POISON:
			# Gesteinskörper: Gift wirkt gar nicht (weder Treffer noch Stacks).
			if element_block.element == Enums.Element.POISON and target.eigenheit == &"gesteinskoerper":
				return {"damage": 0, "stacks": 0, "kind": "", "effective": false, "notiz": ""}
			return {"damage": battle.preview_mitigated(actor, target,
					Battle.element_treffer_roh(raw, element_block, signatur),
					Enums.DamageAxis.MAGICAL, [], pierce),
				"kind": "brand" if element_block.element == Enums.Element.FIRE else "gift",
				"effective": schwaeche, "notiz": "",
				"stacks": Battle.element_stack_zahl(raw, element_block, signatur, stack_bonus, nass)}
		Enums.Element.ICE:
			raw *= Battle.EIS_SCHADEN * Battle._signatur_schaden(signatur)
			if nass:
				notiz = "einfrieren"
		Enums.Element.LIGHTNING:
			raw *= Battle.BLITZ_SCHADEN * Battle._signatur_schaden(signatur) \
				* Battle.nass_faktor(Enums.Element.LIGHTNING, target)
		Enums.Element.WATER:
			raw *= Battle.WASSER_SCHADEN * Battle._signatur_schaden(signatur)
			if not nass:
				notiz = "durchnaesst"
			nass = false  # Wasser selbst hat keinen Bonus auf Durchnässte
		Enums.Element.EARTH:
			# Wie im Kampf: Rüstung gegen Stumpf statt Magieresistenz; ein
			# eingefrorenes Ziel zerschmettert (preview_mitigated).
			if nass:
				notiz = "schlamm"
			return {"damage": battle.preview_mitigated(actor, target, raw * Battle.ERDE_SCHADEN,
				Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.BLUNT], pierce),
				"stacks": 0, "kind": "", "notiz": notiz,
				"effective": schwaeche or nass or target.has_status(Enums.Status.FROZEN)}
		Enums.Element.HOLY:
			var holy_raw := raw * (Battle.HOLY_UNDEAD_BONUS if target.is_undead else 1.0)
			return {"damage": battle.preview_mitigated(actor, target, holy_raw,
				Enums.DamageAxis.MAGICAL, [], pierce),
				"stacks": 0, "kind": "", "notiz": "", "effective": target.is_undead or schwaeche}
		_:
			nass = false  # Heilig und Dunkel: kein Bonus auf Durchnässte
	return {"damage": battle.preview_mitigated(actor, target, raw,
		Enums.DamageAxis.MAGICAL, [], pierce),
		"stacks": 0, "kind": "", "notiz": notiz, "effective": schwaeche or nass}


func _set_enemy_buttons_enabled(enabled: bool) -> void:
	for enemy in _enemy_buttons:
		var button: Button = _enemy_buttons[enemy]
		button.disabled = not (enabled and enemy.is_alive())
		# Sofort wieder fokussierbar: Das Theme nimmt gesperrte Knöpfe aus der
		# Fokus-Kette und gibt sie erst nach dem Neuzeichnen zurück — zu spät
		# für den Startfokus der Zielwahl (er ging ins Leere).
		if not button.disabled:
			button.focus_mode = Control.FOCUS_ALL


func _clear_actions() -> void:
	for child in _action_box.get_children():
		child.queue_free()
	KampfUi.befehle_aufploppen(_action_box)
	# Jeder Menüwechsel räumt den Zielring ab; die Zielwahl setzt ihn neu.
	if _buehne != null:
		_buehne.ziel_markieren(null)


## Ring am Boden unter dem Ziel der Zielwahl: der Gegner mit dem Tastatur-
## Fokus (Fokusfarbe), sonst der unter dem Mauszeiger (Gold).
func _ziel_zeigen() -> void:
	if _buehne == null:
		return
	var ziel: Combatant = null
	var farbe := "fokus"
	if _selecting_target:
		var fokus := get_viewport().gui_get_focus_owner()
		for enemy in _enemy_buttons:
			if _enemy_buttons[enemy] == fokus:
				ziel = enemy
		if ziel == null and _ziel_maus != null and _enemy_buttons.has(_ziel_maus) and _ziel_maus.is_alive():
			ziel = _ziel_maus
			farbe = "gold"
	_buehne.ziel_markieren(ziel, farbe)


# --- Kampfende --------------------------------------------------------------

func _on_battle_ended(victory: bool) -> void:
	_auftritt_beenden()  # Co-op: Ein Hinterhalt kann unter dem Banner enden
	# Das Fenster erscheint mitten in der Runde: Wer Pausen wegdrückt, soll
	# mit dem nächsten Druck nicht „Weiter“ auslösen.
	if _pause_abkuerzbar():
		_bestaetigen_gesperrt_bis = Time.get_ticks_msec() + BESTAETIGEN_SPERRE_MS
	_clear_actions()
	# Boss besiegt: Die Bühne spielt seinen Tod (Wanken, Zerfall). Alles, was
	# das Kampfende ausmacht, geschieht trotzdem sofort — Beute, Lauf-Stand,
	# Abschluss für das Fenster-X, Meldung an die Mitspieler. Nur das Fenster
	# selbst erscheint erst danach (ganz unten).
	_ergebnis_verzug = _buehne.boss_tod_rest() if victory and _buehne != null else 0.0
	# Endet der Kampf mitten in einem Zug, ist dessen Schlag noch nicht zu sehen:
	# Auch dann erscheint das Fenster erst danach.
	var mitten_im_zug := _resolving and _buehne != null
	if mitten_im_zug:
		_ergebnis_verzug = maxf(_ergebnis_verzug, KampfUi.LETZTER_SCHLAG)
	# Ergebnisfenster der Bildschirm-Vorlage (Rand, Tafel, Titel wie überall).
	var fenster := Bildschirm.fenster(self)
	var center: CenterContainer = fenster["mitte"]
	var panel: PanelContainer = fenster["tafel"]
	# Mehrseitiges Ergebnis (Spieltest: „zu viel Zeug auf einmal“):
	# Seite 1 = Ausgang + Beute · Seite 2 = Level-Ups + Punkte verteilen
	# (entfällt, wenn sie leer ist).
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.FENSTER_ABSTAND)
	panel.add_child(box)
	var level_box := VBoxContainer.new()
	level_box.add_theme_constant_override("separation", UiTheme.FENSTER_ABSTAND)
	panel.add_child(level_box)

	box.add_child(Bildschirm.fenster_titel(Loc.pick("Sieg!", "Victory!") if victory
		else Loc.pick("Niederlage …", "Defeat …")))
	Settings.kampf_tempo_anwenden(false)
	var diebesgold := _diebesgold_abziehen()
	if diebesgold > 0:
		var dieb_label := Label.new()
		dieb_label.text = Loc.pick("Gestohlen: %d Gold", "Stolen: %d gold") % diebesgold
		dieb_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(dieb_label)
	# Helden, die mit diesem Sieg aufgestiegen sind (ihre Karten leuchten auf).
	var aufgestiegen: Array[Combatant] = []
	var fund_zeilen: Array[BeuteZeile] = []  ## anwählbare Funde der Beute-Seite

	# Beute und XP gibt es nur für Dungeon-Kämpfe (der Menü-Testkampf wäre
	# sonst eine kostenlose Farm).
	var karte := _regel_karte()
	if victory and karte != null:
		var run_affixes: Array[StringName] = karte.card_affix_ids
		var ebene := int(GameState.current_run.get("floor", 0))
		# Gegnerstufe der Ebene (endlose Ebenen): Darauf würfelt die Beute, und
		# daran hängen die Boss-Aufträge und ob ein Boss zählt.
		var tier := DungeonGenerator.gegner_stufe(karte, ebene)
		# Jagd-Aufträge des Händlers zählen jeden echten Kill mit. Zwei Körper
		# eines großen Bosses (Zwillinge) sind ein Sieg.
		var gezaehlte: Array[Combatant] = []
		for foe in battle.enemies:
			if not foe.is_summon and not _zweiter_boss_koerper(foe):
				gezaehlte.append(foe)
		GameState.note_kills(gezaehlte.size())
		for foe in gezaehlte:
			GameState.record_kill(foe.archetype_id)
		# Händler-Aufträge mit Bezug zum Bestiarium (Grundtyp, Elite-Merkmal, Boss).
		var gefallene: Array = []
		for foe in gezaehlte:
			if not foe.is_alive():
				gefallene.append(foe)
		MerchantOrders.kampf_zaehlen(GameState.merchant_orders, gefallene,
			bool(_dungeon_context["is_boss"]), karte, tier)
		GameState.bilanz_add("kaempfe")
		GameState.chronik_add("kaempfe")
		# XP wird auf die Helden im Kampf GETEILT (auch Gefallene bekommen
		# ihren Anteil — kein Feel-Bad), jeder mit seinem Level-Faktor.
		# Beschwörungen geben weder XP noch Beute.
		var real_foes: Array[Combatant] = []
		for foe in battle.enemies:
			if not foe.is_summon:
				real_foes.append(foe)
		var helden_im_kampf: Array[Combatant] = []
		for member in _fighting_party:
			if not member.is_summon:
				helden_im_kampf.append(member)
		var is_boss_kampf: bool = _dungeon_context["is_boss"]
		# Serie des Laufs: Bonus auf XP und Beute dieses Kampfs (im Co-op ruht sie).
		var serie := GameState.serie()
		var serien_faktor := DungeonGenerator.serien_faktor(serie)
		if serie > 0:
			var serien_label := Label.new()
			serien_label.text = DungeonGenerator.serien_zeile(serie)
			serien_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			serien_label.add_theme_color_override("font_color", UiTheme.INFO)
			box.add_child(serien_label)
		# Ob dieser Boss für Serie, Echo und Mini-Medaille zählt, entscheidet das
		# Level VOR den Sieg-XP.
		var medaille_moeglich := is_boss_kampf and not GameState.partei_ueberlegen(tier)
		if is_boss_kampf:
			GameState.serien_boss_merken(helden_im_kampf)
			var gross := GrosseBosse.auf_karte(karte, ebene)
			var essenzen_vorher := GameState.essenzen_verdient(gross)
			for eintrag: Array in KampfUi.erstsieg_zeilen(_boss_sieg_buchen(karte, ebene, tier)):
				if eintrag[1] == &"" and eintrag[2] == &"":
					box.add_child(eintrag[0])
				else:
					_beute_zeile(box, eintrag[0], eintrag[1], null, eintrag[2])
			if GameState.essenzen_verdient(gross) > essenzen_vorher:
				box.add_child(KampfUi.essenz_zeile(gross))
		var xp_total := LootGenerator.xp_fuer(real_foes, is_boss_kampf, run_affixes, -1, serien_faktor)
		# Nachzügler-Bonus: der niedrigste Held bekommt die Hälfte (VOR dem
		# Level-Up berechnen — sonst verschiebt der erste Aufstieg die Verteilung).
		var xp_je_held := LootGenerator.xp_fuer_helden(real_foes, is_boss_kampf, run_affixes,
			helden_im_kampf, serien_faktor)
		var xp_label := Label.new()
		# Überschrift = tatsächlich verteilte XP (mit Level-Faktor je Held),
		# nicht die Kampf-XP davor (Spieltest 2026-10-22: +532 bei 4 × 122).
		var xp_verteilt := 0
		for teil_xp in xp_je_held.values():
			xp_verteilt += int(teil_xp)
		xp_label.text = "+%d XP" % (xp_verteilt if helden_im_kampf.size() > 0 else xp_total)
		if helden_im_kampf.size() > 1:
			var teile: Array[String] = []
			var verteilung := LootGenerator.xp_verteilung(helden_im_kampf)
			for member in helden_im_kampf:
				var teil := "%s +%d" % [member.display_name, int(xp_je_held[member])]
				if verteilung[member] > 1.0 / helden_im_kampf.size() + 0.001:
					teil += Loc.pick(" (Nachzügler)", " (catching up)")
				teile.append(teil)
			xp_label.text += "\n" + "  ·  ".join(teile)
		xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		xp_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(xp_label)
		# Neue Klötze (BlockLibrary.aufstieg_text) » Zeilen der Helden, die sie bekommen.
		var aufstiege := {}
		for member in _fighting_party:
			var peak_vorher := member.peak_level
			# Vorher merken: Punkte je Stufe steigen ab Level 100, Slots hängen
			# am Höchstlevel (nach einer Wiedergeburt kein neuer Slot).
			var punkte_vorher := member.stat_points
			var slots_vorher := member.skill_slots()
			var gained := member.gain_xp(int(xp_je_held.get(member, 0)))
			if not member.has_meta(&"guest_peer"):
				# Lauf-Bilanz: nur eigene Helden (Gäste zählen bei sich).
				GameState.bilanz_add("xp", int(xp_je_held.get(member, 0)))
				GameState.bilanz_add("level_auf", gained)
			if gained > 0:
				aufgestiegen.append(member)
				# Skillbau 3.0: jeder Aufstieg bringt (fast immer) einen neuen Klotz.
				var neu := BlockLibrary.aufstieg_text(member.level - gained, member.level, member.rebirths, peak_vorher)
				if not aufstiege.has(neu):
					aufstiege[neu] = []
				aufstiege[neu].append(KampfUi.aufstieg_zeile(member.display_name, member.level,
					member.stat_points - punkte_vorher,
					Combatant.skill_punkte_bis(member.level) - Combatant.skill_punkte_bis(member.level - gained),
					member.skill_slots() - slots_vorher))
		# Gleiche Klötze stehen einmal da, unter allen Helden, die sie bekommen.
		for neu: String in aufstiege:
			for zeile: Label in aufstiege[neu]:
				level_box.add_child(zeile)
			if neu.is_empty():
				continue
			var neu_label := Label.new()
			neu_label.text = neu + Loc.pick("  — in der Werkstatt (Taste %s)", "  — in the workshop (key %s)") \
				% Settings.key_name(&"open_workshop")
			neu_label.add_theme_color_override("font_color", UiTheme.GOLD)
			neu_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			neu_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			level_box.add_child(neu_label)

		# Bank-Helden trainieren mit (10 %, bis 5 Level unter der Party).
		var bank_auf := GameState.bank_mittraining(xp_total)
		if not bank_auf.is_empty():
			var bank_label := Label.new()
			bank_label.text = Loc.pick("Auf der Bank mittrainiert: %s", "Trained on the bench: %s") % ", ".join(bank_auf)
			bank_label.modulate = UiTheme.INFO
			bank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			level_box.add_child(bank_label)

		# Kein Verschnaufen (Lutz 2026-11-09): HP und MP bleiben vom Kampfende,
		# Gefallene bleiben gefallen — Tränke, Schreine und Wiederbeleben zählen.

		var rng := RandomNumberGenerator.new()
		rng.randomize()
		# Glück der Party zahlt auf die Beute ein (Gold + Drop-Chance).
		var luck_sum := 0
		for member in _fighting_party:
			luck_sum += member.stat(&"luck")
		# Portal-Karten zählen ihre Ebenen selbst und haben keinen großen Boss.
		var loot := LootGenerator.roll_battle_loot(
			real_foes, tier, is_boss_kampf, rng,
			luck_sum / maxi(1, _fighting_party.size()), karte.legendary,
			serien_faktor, is_boss_kampf and not GameState.im_portal()
				and DungeonGenerator.ist_grosser_boss(ebene))
		if &"reich" in run_affixes:
			loot["gold"] = roundi(loot["gold"] * 1.6)
		# Blitzsieg (Battle): schneller Sieg ohne Boss bringt mehr Gold.
		var blitz := battle.blitzsieg_gold(loot["gold"])
		loot["gold"] += blitz
		# Höchstens loot["deckel"] Teile bleiben Gegenstände, der Rest ist Gold.
		var gedeckelt := GameState.beute_deckeln(loot["items"], loot["deckel"])
		var gold_gesamt: int = loot["gold"] + gedeckelt["gold"]
		GameState.gold += gold_gesamt
		GameState.bilanz_add("gold", gold_gesamt)
		var gold_label := Label.new()
		gold_label.text = "+%d Gold" % gold_gesamt
		gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_beute_zeile(box, gold_label, &"gold")
		if blitz > 0:
			box.add_child(KampfUi.blitzsieg_zeile(blitz, battle.round_number))
		if int(gedeckelt["anzahl"]) > 0:
			box.add_child(KampfUi.ueberschuss_zeile(int(gedeckelt["anzahl"]), int(gedeckelt["gold"])))
		var verkauft_anzahl := 0
		var verkauft_gold := 0
		for item in gedeckelt["items"]:
			# Auto-Verkauf-Filter zuerst; sonst: Taschen voll » der Gegenstand
			# wartet (Fenster danach im Dungeon).
			var weg := GameState.beute_aufnehmen(item)
			GameState.bilanz_item(item.rarity)
			if weg == GameState.BeuteWeg.VERKAUFT:
				verkauft_anzahl += 1
				verkauft_gold += LootGenerator.sell_price(item)
				continue
			var drin := weg == GameState.BeuteWeg.TASCHEN
			var item_label := Label.new()
			item_label.text = "%s (%s)%s" % [item.get_display_name(),
				LootGenerator.rarity_name(item.rarity),
				"" if drin else Loc.pick(" — Taschen voll (%d/%d), wartet", " — bags full (%d/%d), waiting")
				% [GameState.inventory.size(), GameState.TASCHEN_LIMIT]]
			item_label.modulate = LootGenerator.RARITY_COLORS[item.rarity]
			if item.rarity >= Enums.Rarity.EPIC:
				_klang_spaeter(&"seltener_fund", 1.2)
			item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var zeile := BeuteZeile.bauen(item,
				_studio if _studio != null and is_instance_valid(_studio) else null, panel)
			box.add_child(zeile)
			_beute_zeile(zeile.inhalt, item_label, &"", item)
			zeile.marken_zeigen(BeuteMarken.marken(item, GameState.eigene_helden()))
			fund_zeilen.append(zeile)
		if not fund_zeilen.is_empty():
			box.add_child(KampfUi.anlegen_zeile())
		if verkauft_anzahl > 0:
			# Eine Sammelzeile statt Dutzender Einzelzeilen.
			_beute_zeile(box, KampfUi.verkauft_zeile(verkauft_anzahl, verkauft_gold), &"gold")
		if medaille_moeglich and rng.randf() < 0.3:
			GameState.medaille()
			var medal_label := Label.new()
			medal_label.text = Loc.pick("+1 Mini-Medaille!", "+1 mini medal!")
			medal_label.modulate = UiTheme.BELOHNUNG
			medal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_beute_zeile(box, medal_label, &"medaille")
		# Gleiche Materialien als EINE Zeile („+5 Wyvernleder“, wie beim Gast).
		var material_anzahl := {}
		for material_id in loot["materials"]:
			GameState.add_material(material_id)
			GameState.bilanz_add("materialien")
			material_anzahl[material_id] = int(material_anzahl.get(material_id, 0)) + 1
		for material_id in material_anzahl:
			var material_label := Label.new()
			material_label.text = "+%d %s" % [material_anzahl[material_id],
				MaterialLibrary.display_name(material_id)]
			material_label.modulate = UiTheme.WERKSTOFF
			material_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_beute_zeile(box, material_label, &"", null, material_id)

		# Co-op: Mitkämpfer-Gäste nehmen dasselbe Paket mit nach Hause —
		# XP auf ihren Helden, Gold/Items/Materialien in ihren Spielstand.
		if not _coop_fighters.is_empty():
			var mats_out := {}
			for material_id in loot["materials"]:
				mats_out[String(material_id)] = int(mats_out.get(String(material_id), 0)) + 1
			var items_out: Array = []
			for item in loot["items"]:
				items_out.append(item.to_dict())
			var im_portal := GameState.im_portal()
			for peer_id in _coop_fighters:
				var gast_xp := int(xp_je_held.get(_gast_held(peer_id), 0))
				# Die Boss-Medaille würfelt jeder Spieler für sich.
				var medaillen := 1 if medaille_moeglich and rng.randf() < 0.3 else 0
				var gewinn := {"xp": gast_xp, "gold": loot["gold"],
					"materials": mats_out, "items": items_out,
					"medaillen": medaillen, "kampf": true, "boss": is_boss_kampf,
					"portal": im_portal, "deckel": loot["deckel"],
					"blitz": blitz, "blitz_runde": battle.round_number}
				if is_boss_kampf and not im_portal:
					gewinn["boss_ebene"] = ebene  # der Einstieg des Gasts wächst mit
				Net.award_guest(peer_id, gewinn)

	# Level-Up? Statuspunkte DIREKT hier verteilen — draußen könnte schon
	# der nächste Gegner warten (Gast-Helden verteilt der Gast bei sich).
	# Nur nach einem Aufstieg eine eigene Seite; sonst ein Hinweis auf der
	# Beute-Seite (Spieltest 2026-10-22: „Level-Aufstiege!“ ohne Aufstieg).
	if victory:
		var gab_aufstieg := level_box.get_child_count() > 0
		var offen: Array[String] = []
		for member in _fighting_party:
			if member.has_meta(&"guest_peer") or member.stat_points <= 0:
				continue
			if gab_aufstieg:
				# Ohne Speichern: Solange das Ergebnis offen ist, sichert nur das Fenster-X.
				level_box.add_child(KampfUi.punkte_knopf(panel, level_box, member, false))
			else:
				offen.append("%s %d" % [member.display_name, member.stat_points])
		if not offen.is_empty():
			var offen_label := Label.new()
			offen_label.text = Loc.pick("Unverteilte Statuspunkte: %s (im Inventar verteilen, Taste %s)",
				"Unspent stat points: %s (spend them in the inventory, key %s)") \
				% ["  ·  ".join(offen), Settings.key_name(&"open_inventory")]
			offen_label.modulate = UiTheme.INFO
			offen_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			offen_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(offen_label)

	if Net.role == Net.Role.HOST and not _dungeon_context.is_empty():
		_broadcast_state()  # Endstand (HP/Status) noch an die Mitkämpfer
		Net.broadcast("battle_ended", {"victory": victory})

	var back := Button.new()
	if _dungeon_context.is_empty():
		back.text = Loc.pick("Zurück zum Menü", "Back to menu")
		GameState.kampf_abschluss = func() -> void: pass  # Ergebnis steht, nichts offen
		back.pressed.connect(func() -> void:
			Blende.zu(MAIN_SCENE, Blende.Art.ORT))
	elif victory:
		# Gegner im Run als besiegt markieren, dann zurück in den Dungeon.
		# Ein Boss ist schon gebucht (_boss_sieg_buchen).
		if not _dungeon_context["is_boss"] and GameState.current_run.get("defeated") is Array:
			GameState.current_run["defeated"].append(_dungeon_context["enemy_id"])
		back.text = Loc.pick("Weiter", "Continue")
		GameState.kampf_abschluss = func() -> void: pass  # Fenster-X: Sieg und Beute bleiben
		# Die drei Angebote eines ersten Siegs stehen fest: gleich sichern, damit
		# kein Abbruch sie neu würfelt. Hier ist alles gebucht.
		if not GameState.boss_wahlen.is_empty():
			GameState.save_game()
		# Nach einem Boss zeigt der Dungeon das Rastlager bzw. das Ende der
		# Portal-Karte (current_run["boss_defeated"]).
		back.pressed.connect(func() -> void:
			Blende.zu(DUNGEON_SCENE, Blende.Art.ORT))
	else:
		# Wipe: zurück in die Stadt. Der Lauf endet, auch aus einer Portal-Karte
		# heraus; XP, Beute und die Einstiege bleiben. Der Bildschirm sagt das,
		# solange der Lauf samt Bilanz noch besteht. Gegen einen Boss stehen davor
		# die Zahlen des Kampfs.
		var bilanz_label := KampfUi.bilanz_zeile(_bilanz())
		if bilanz_label != null:
			box.add_child(bilanz_label)
		for zeile in GameState.niederlage_zeilen():
			var zeile_label := Label.new()
			zeile_label.text = zeile
			zeile_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			zeile_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(zeile_label)
		back.text = Loc.pick("Zurück in die Stadt", "Back to town")
		var lauf_ende := GameState.clear_run.bind(GameState.AUSGANG_NIEDERLAGE)
		GameState.kampf_abschluss = lauf_ende  # Fenster-X: Niederlage bleibt
		back.pressed.connect(func() -> void:
			GameState.kampf_abschluss = Callable()
			lauf_ende.call()
			Blende.zu(MAIN_SCENE, Blende.Art.ORT))

	# Seiten zusammensetzen: nur gefüllte kommen in die Reihenfolge;
	# „Weiter »“ blättert, der Abschluss-Knopf sitzt auf der letzten Seite.
	if level_box.get_child_count() > 0:
		var level_head := Bildschirm.fenster_titel(Loc.pick("Level-Aufstiege!", "Level-ups!"))
		level_box.add_child(level_head)
		level_box.move_child(level_head, 0)
	# Viel Beute (Stufe 20, volle Taschen): der Inhalt unter dem Titel wird
	# eine Scroll-Liste mit Höchsthöhe — die Knöpfe darunter bleiben im Bild.
	for seite in [box, level_box]:
		if seite.get_child_count() > 1:
			Bildschirm.liste_einbauen(seite)
	var pages: Array[VBoxContainer] = [box]
	if level_box.get_child_count() > 0:
		pages.append(level_box)
	# Alle Seiten liegen übereinander im Panel: leere/verdeckte ausblenden und
	# Mausklicks durchlassen — sonst schluckte eine leere Seite obendrauf
	# jeden Klick auf „Weiter“ (Spieltest 2026-10-19).
	for seite in [box, level_box]:
		seite.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seite.visible = seite == pages[0]
	for i in pages.size() - 1:
		var current: VBoxContainer = pages[i]
		var next_page: VBoxContainer = pages[i + 1]
		var next_button := Button.new()
		next_button.text = Loc.pick("Weiter »", "Next »")
		next_button.pressed.connect(func() -> void:
			next_button.release_focus()  # unsichtbar gewordene Knöpfe halten sonst den Fokus
			current.visible = false
			next_page.visible = true
			UiTheme.focus_first_button(next_page))
		current.add_child(next_button)
	pages[pages.size() - 1].add_child(back)
	BeuteZeile.verketten(fund_zeilen, box)
	# Tastatur: nur das Ergebnis-Fenster ist erreichbar (die Gegner-Ziele
	# dahinter nicht mehr), ab der ersten Seite bedienbar.
	var fokus := get_viewport().gui_get_focus_owner()
	if fokus != null and not center.is_ancestor_of(fokus):
		fokus.release_focus()
	var zeigen := func() -> void:
		KampfUi.banner_weg(self)
		center.visible = true
		Music.play(&"sieg" if victory else &"niederlage", 0.25)
		UiTheme.fokus_einsperren(center)
		UiTheme.focus_first_button(pages[0])
		_aufstieg_feiern(aufgestiegen, center)
		if victory:
			if aufgestiegen.is_empty():
				Sfx.play(&"erfahrung")  # ein Level-Aufstieg klingt schon selbst
			get_tree().create_timer(0.35).timeout.connect(Sfx.play.bind(&"gold"))
	center.z_index = KampfUi.ERGEBNIS_EBENE
	if _ergebnis_verzug > 0.0:
		center.visible = false
		_nach_dem_kampf(center, zeigen, mitten_im_zug)
	else:
		zeigen.call()


## Zeigt das Ergebnisfenster, sobald der letzte Schlag zu sehen war und ein
## besiegter Boss zerfallen ist. Wer währenddessen die Bestätigen-Taste drückt,
## löst damit nicht „Weiter“ aus.
func _nach_dem_kampf(fenster: Control, zeigen: Callable, mitten_im_zug: bool) -> void:
	if mitten_im_zug:
		var frist := Time.get_ticks_msec() + KampfUi.LETZTER_SCHLAG_FRIST_MS
		while is_inside_tree() and not _letzter_zug_gezeigt and Time.get_ticks_msec() < frist:
			await get_tree().process_frame
		if is_inside_tree():
			await get_tree().create_timer(KampfUi.LETZTER_SCHLAG_LUFT).timeout
	if not is_inside_tree():
		return
	await KampfUi.boss_tod_abwarten(_buehne, fenster)
	if not is_inside_tree():
		return
	if _pause_abkuerzbar():
		_bestaetigen_gesperrt_bis = Time.get_ticks_msec() + BESTAETIGEN_SPERRE_MS
	zeigen.call()


## Level-Up im Sieg-Fenster: der Klang einmal, und die Party-Karte jedes
## aufgestiegenen Helden leuchtet golden auf (unter dem Fenster, das über
## den Karten liegen kann).
func _aufstieg_feiern(helden: Array[Combatant], fenster: Control) -> void:
	if helden.is_empty():
		return
	Sfx.play(&"level_up")
	if _buehne == null:
		return
	for held in helden:
		if _panels.has(held):
			_buehne.effekte.aufstieg((_panels[held]["root"] as Control).get_global_rect(), fenster)


## Beute-Zeile im Sieg-Fenster: kleines Icon links neben dem Text (Symbol
## für Gold/Medaille, sonst Ausrüstung bzw. Material). Ohne
## Studio (Headless-Tests ohne Bühne) nur der Text. Die Icon-Texturen kommen
## erst im nächsten Bild (_beute_icons_setzen): der Fensteraufbau mit vielen
## Drops bleibt so schnell wie ohne Icons.
const BEUTE_ICON := 28
const BEUTE_ICONS_JE_BILD_US := 2000
var _beute_icons: Array = []  ## [TextureRect, symbol, base, material_id]
var _beute_textfarbe := Color.TRANSPARENT  ## Theme-Textfarbe (einmal nachgeschlagen)
var _beute_textfarbe_da := false


func _beute_zeile(box: VBoxContainer, label: Label, symbol: StringName, gegenstand: ItemInstance = null,
		material_id: StringName = &"") -> void:
	if _studio == null or not is_instance_valid(_studio):
		box.add_child(label)
		return
	# Zeilenfarbe über modulate färbte das Icon mit: gleiche Farbe als
	# font_color (Theme-Grundfarbe einmal je Fenster nachschlagen). Alles
	# VOR dem Einhängen einstellen — sonst rechnet jede Änderung die Liste
	# neu (bei 150+ Zeilen spürbar).
	if label.modulate != Color.WHITE and not label.has_theme_color_override("font_color"):
		if not _beute_textfarbe_da:
			_beute_textfarbe = box.get_theme_color("font_color", "Label")
			_beute_textfarbe_da = true
		label.add_theme_color_override("font_color", _beute_textfarbe * label.modulate)
		label.modulate = Color.WHITE
	var bild := UiHolz.icon_im_text(label, BEUTE_ICON)
	box.add_child(label)
	if _beute_icons.is_empty():
		_beute_icons_setzen.call_deferred()
	_beute_icons.append([bild, symbol, gegenstand, material_id])


func _beute_icons_setzen() -> void:
	var liste := _beute_icons.duplicate()
	_beute_icons.clear()
	var start := Time.get_ticks_usec()
	for e in liste:
		if _studio == null or not is_instance_valid(_studio):
			return
		var bild: TextureRect = e[0]
		if not is_instance_valid(bild):
			continue
		# Figuren erst beim Rendern bauen (verteilt auf die nächsten Bilder).
		_studio.bauen_verzoegern = true
		if e[2] != null:
			bild.texture = GegenstandIcons.textur_item(_studio, e[2])
		elif e[3] != &"":
			bild.texture = VorratIcons.material(_studio, e[3])
		else:
			bild.texture = VorratIcons.symbol(_studio, e[1])
		_studio.bauen_verzoegern = false
		if Time.get_ticks_usec() - start > BEUTE_ICONS_JE_BILD_US:
			await get_tree().process_frame  # neue Texturen auf mehrere Bilder verteilt
			start = Time.get_ticks_usec()


## Boss besiegt, im Haupt-Dungeon wie im Portal: Boss-Merker des Laufs,
## Einstieg, Echo, Chronik und Boss-Aufträge — einmal je Boss. Beute und
## Buchung entstehen im selben Bild: Ein Spielstand enthält beides oder nichts.
## Liefert den Erstsieg über einen großen Boss (GameState.boss_besiegt), sonst {}.
func _boss_sieg_buchen(karte: DungeonCard, ebene: int, stufe: int) -> Dictionary:
	if GameState.current_run.get("boss_defeated", false):
		return {}
	GameState.current_run["boss_defeated"] = true
	var ergebnis: Dictionary = GameState.boss_besiegt(ebene)
	GameState.note_boss_cleared(karte.biome, stufe)
	return ergebnis.get("erstsieg", {})


# --- UI-Aufbau --------------------------------------------------------------

func _build_layout() -> void:
	# Biom-Stil mit der Varianten-Abwandlung der Karte (BiomStil.fuer_karte).
	var stil := DungeonWelt3D.biom_stil(Enums.Biome.FOREST)
	var karte := GameState.current_run.get("card") as DungeonCard
	if karte != null:
		stil = DungeonWelt3D.karten_stil(karte)
	# Arena eines großen Bosses. Die Gegner stehen hier noch im wartenden Kampf:
	# _ready liest ihn erst nach dem Aufbau aus.
	for foe: Combatant in GameState.pending_battle.get("enemies", []):
		if foe.grosser_boss != &"":
			stil = BossArena.stil(stil, foe.grosser_boss)
			break
	_buehne = KampfBuehne3D.new()
	add_child(_buehne)
	_buehne.aufbauen(stil)
	_buehne.effekte.ui = self
	_studio = PortraitStudio.new()
	add_child(_studio)

	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 16)
	root.add_theme_constant_override("margin_top", 12)
	root.add_theme_constant_override("margin_right", 16)
	root.add_theme_constant_override("margin_bottom", 12)
	add_child(root)

	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation", 10)
	root.add_child(main)

	_info_label = Label.new()
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main.add_child(_info_label)

	# Zugreihenfolge-Leiste: wer ist jetzt und als Nächstes dran.
	var turn_center := CenterContainer.new()
	main.add_child(turn_center)
	_turn_bar = HBoxContainer.new()
	_turn_bar.add_theme_constant_override("separation", 6)
	_turn_bar.custom_minimum_size.y = KampfUi.ZUG_HOEHE
	turn_center.add_child(_turn_bar)

	# Gegner stehen unten in ihrem Bereich: über ihnen bleibt Platz für die
	# Figuren unter dem Meldungsfenster.
	var enemy_center := VBoxContainer.new()
	enemy_center.alignment = BoxContainer.ALIGNMENT_END
	enemy_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(enemy_center)
	_enemy_row = KampfUi.gegnerreihe(GEGNER_ABSTAND)  # passt sich der Gegnerzahl an (bis 8)
	_enemy_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	enemy_center.add_child(_enemy_row)

	var unten := KampfUi.unterer_bereich(main, enemy_center)
	_log_label = unten["log"]
	_party_row = unten["party"]
	_action_box = unten["aktionen"]
	_buehne.deckel = unten["meldung"]  # Riesen-Bosse bleiben unter dem Meldungsfenster
	# Tooltip-Tafel der Zielwahl per Tastatur: unter dem Gegner (über Log und
	# Party-Karten) — die anderen Gegner mit ihrer Schadensvorschau und die
	# Befehlsspalte mit „Zurück“ bleiben frei.
	UiTheme.fokus_tafel_platz(_enemy_row, SIDE_BOTTOM, [_enemy_row, unten["spalte"]])


func _gegner_einreihen(enemy: Combatant) -> void:
	KampfUi.gegner_einreihen(_enemy_row, _make_enemy_panel(enemy), enemy.boss_figur,
		enemy.is_boss and enemy.boss_figur in BossBau.ARTEN)


func _make_enemy_panel(enemy: Combatant) -> Control:
	var button := Button.new()
	button.flat = true
	button.disabled = true
	button.pressed.connect(_on_enemy_clicked.bind(enemy))
	# Zielwahl: Ring am Boden unter dem Gegner mit Fokus bzw. Mauszeiger.
	button.focus_entered.connect(_ziel_zeigen)
	button.focus_exited.connect(_ziel_zeigen)
	button.mouse_entered.connect(func() -> void:
		_ziel_maus = enemy
		_ziel_zeigen())
	button.mouse_exited.connect(func() -> void:
		if _ziel_maus == enemy:
			_ziel_maus = null
		_ziel_zeigen())
	_enemy_buttons[enemy] = button

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 4)
	_ignore_mouse_recursive(box)
	button.add_child(box)

	var sprite_center := CenterContainer.new()
	box.add_child(sprite_center)
	var hf := KampfUi.figur_faktor(self)
	var groesse := roundi(128 * enemy.sprite_scale * (1.2 if enemy.is_boss else 1.0) * hf)
	# Regelzeile großer Bosse: Das Feld ist von Anfang an um sie höher. Reicht
	# das Bild dafür nicht, wird die Figur etwas kleiner. Bei niedrigem Bild
	# (130 % Oberfläche) gilt das für jeden Boss, sonst fehlten unten Befehle.
	var mit_regel := (enemy.is_boss and enemy.boss_figur != &"") or not battle.regel_anzeige(enemy).is_empty()
	var regel_hoehe := KampfUi.REGEL_HOEHE if mit_regel else 0
	if mit_regel or (enemy.is_boss and KampfUi.enge_hoehe(self)):
		groesse = mini(groesse, KampfUi.figur_hoechstens(self, GEGNER_HOEHE - 64.0 + regel_hoehe))
	var luft := KampfUi.figur_luft(groesse)
	button.custom_minimum_size = Vector2(maxf(GEGNER_BREITE, groesse + 16) + SCHILD_ZUGABE,
		GEGNER_HOEHE - 64.0 + maxf(64.0 * hf, groesse) + luft.custom_minimum_size.y + regel_hoehe)
	# Unsichtbarer Platzhalter: hier steht die 3D-Figur der Arena. Puls- und
	# Wackel-Tweens laufen weiter auf ihm, die Figur übernimmt sie.
	var sprite := Control.new()
	sprite.custom_minimum_size = Vector2(groesse, groesse)
	sprite.pivot_offset = Vector2(groesse, groesse) * 0.5
	sprite_center.add_child(sprite)
	button.set_meta(&"figur_platz", sprite)  # KampfUi.gegnerreihe_einpassen
	sprite.set_meta(&"luft", luft.custom_minimum_size.y + 4.0)  # bis zum Schild, KampfBuehne3D
	if enemy.is_boss:
		button.set_meta(&"boss_panel", true)  # bei 7–8 Gegnern breiter (KampfUi.BOSS_PANEL_BREITE)
	_buehne.anmelden(enemy, sprite, FigurenBau.fuer_kaempfer(enemy), enemy.is_alive)

	# Schild unter der Figur (KampfUi.gegner_schild): Name, HP, Werte, Chips.
	box.add_child(luft)
	var schild := KampfUi.gegner_schild(enemy.display_name, enemy.is_boss, mit_regel)
	box.add_child(schild["root"])
	button.set_meta(&"werte", schild["werte"])  # KampfUi.gegnerreihe_einpassen
	var hp_bar: ProgressBar = schild["hp"]
	hp_bar.max_value = enemy.max_hp
	hp_bar.value = enemy.hp

	# Typ-Chips (Pokémon-Stil): Angriffselemente + Untot auf einen Blick —
	# vor der Rüstungslücke und den entdeckten Schwächen.
	var chips: Container = schild["chips"]
	var typen: Array[Control] = []
	for element in _attack_elements(enemy):
		var element_block := BlockLibrary.element_block(element)
		if element_block != null:
			typen.append(_make_type_chip(element_block.display_name,
				ELEMENT_CHIP_COLORS.get(element, Color.WHITE)))
	if enemy.is_undead:
		typen.append(_make_type_chip(Loc.pick("Untot", "Undead"), UNDEAD_CHIP_COLOR))
	for i in typen.size():
		chips.add_child(typen[i])
		chips.move_child(typen[i], i)

	# Entdeckte Schwächen/Resistenzen (▲ schwach · ▼ resistent).
	KampfUi.wissen_chips(schild["wissen"], KampfUi.element_wissen(enemy))
	# Verteidigung auf einen Blick: physisch (Rüstung) vs. magisch (Resistenz).
	# Wird laufend aktualisiert (Haltungswechsel, Steinpanzer-Bruch!).
	_abwehr_zeigen(enemy, schild)

	# Schadensvorschau der Zielwahl und Status stehen frei unter dem Schild.
	var preview_label := KampfUi.vorschau_feld(luft, box, enemy.stand_max > 0)

	var status_label := Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	status_label.add_theme_constant_override("outline_size", 4)
	status_label.add_theme_color_override("font_outline_color", Color(UiTheme.KERBE, 0.9))
	box.add_child(status_label)

	# Ausführliche Infos beim Draufzeigen (auch bei gesperrtem Button sichtbar).
	button.tooltip_text = _enemy_tooltip(enemy)

	_ignore_mouse_recursive(box)
	_panels[enemy] = {"root": button, "hp": hp_bar, "status": status_label,
		"sprite": sprite, "preview": preview_label, "name": schild["name"],
		"schild": schild, "wissen": schild["wissen"]}
	return button


## Wertzeile und Rüstungslücke im Schild eines Gegners (abwehr_werte).
func _abwehr_zeigen(gegner: Combatant, schild: Dictionary) -> void:
	var werte := abwehr_werte(gegner)
	KampfUi.schild_werte(schild, werte["ruestung"], werte["magie"], werte["luecke"])


## Alle Elemente, mit denen dieser Gegner angreift (aus seinem Skill-Pool).
func _attack_elements(combatant: Combatant) -> Array:
	var found: Array = []
	for skill in combatant.skills:
		var element_block := skill.get_element()
		if element_block != null and element_block.element not in found:
			found.append(element_block.element)
	return found


## Kleiner farbiger Typ-Chip (Pokémon-Stil) für die Gegner-Panels.
func _make_type_chip(text: String, color: Color) -> Control:
	var chip := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color.r, color.g, color.b, 0.22)
	style.border_color = color
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	chip.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_MARKE)
	label.add_theme_color_override("font_color", color.lightened(0.35))
	chip.add_child(label)
	return chip


## Hat die Kampfregel einen eigenen Verlust an Standfestigkeit (stand_verlust)?
## Dann sagt der Regeltext, was Treffer nehmen. Überschriebene Methoden führt
## die Liste doppelt: die eigene und die geerbte.
func _regel_aendert_stand() -> bool:
	return battle.regel != null and (battle.regel.get_script() as Script).get_script_method_list().filter(
		func(m: Dictionary) -> bool: return m["name"] == "stand_verlust").size() > 1


## Tooltip mit allem, was man über den Gegner wissen will: Typen, Verteidigung,
## Element-Auswirkungen und seine Angriffe.
func _enemy_tooltip(enemy: Combatant) -> String:
	var lines: Array[String] = [enemy.display_name]
	var grosser_boss := _grosser_boss_von(enemy)
	if grosser_boss != &"":
		lines.append(GrosseBosse.regel_text(grosser_boss))
	var elements := _attack_elements(enemy)
	var type_names: Array[String] = []
	for element in elements:
		var element_block := BlockLibrary.element_block(element)
		if element_block != null:
			type_names.append(element_block.display_name)
	if enemy.is_undead:
		type_names.append(Loc.pick("Untot", "Undead"))
	if not type_names.is_empty():
		lines.append(Loc.pick("Typen: ", "Types: ") + ", ".join(type_names))
	lines.append(abwehr_text(enemy))
	if enemy.stand_max > 0:
		var stand_zeile := Loc.pick("Standfestigkeit: Direkte Treffer senken sie (Schwäche: 2). Bei 0 taumelt der Boss in der nächsten Runde.",
			"Poise: direct hits lower it (weakness: 2). At 0 the boss staggers in the next round.")
		if _regel_aendert_stand():
			stand_zeile = Loc.pick("Standfestigkeit: Bei 0 taumelt der Boss in der nächsten Runde.",
				"Poise: at 0 the boss staggers in the next round.")
		if enemy.level > Battle.STAND_AB:
			stand_zeile += Loc.pick(" Solange er steht, erleidet er weniger Schaden.",
				" While it stands, it takes less damage.")
		lines.append(stand_zeile)
	for element in elements:
		if not element_hinweis(element).is_empty():
			lines.append(element_hinweis(element))
	if enemy.is_undead:
		lines.append(Loc.pick("Untot: nimmt ×1,5 Schaden von Heilig.", "Undead: takes ×1.5 damage from holy."))
	if not enemy.skills.is_empty():
		var skill_names: Array[String] = []
		for skill in enemy.skills:
			skill_names.append(skill.display_name)
		lines.append(Loc.pick("Angriffe: ", "Attacks: ") + ", ".join(skill_names))
	if enemy.loot_mult > 1.0:
		lines.append(Loc.pick("Beute ×%s", "Loot ×%s") % Loc.zahl(enemy.loot_mult, 1))
	if enemy.eigenheit != &"":
		if GameState.kennt_eigenheit(String(enemy.archetype_id)):
			lines.append(Loc.pick("Eigenheit — %s: %s", "Trait — %s: %s")
				% [Eigenheiten.name_von(enemy.eigenheit), Eigenheiten.text_von(enemy.eigenheit)])
		else:
			lines.append(Loc.pick("Eigenheit — unentdeckt", "Trait — undiscovered"))
	elif enemy.eigenheit_aufgehoben != &"" and GameState.kennt_eigenheit(String(enemy.archetype_id)):
		lines.append(Loc.pick("Eigenheit — %s: in diesem Kampf aufgehoben", "Trait — %s: cancelled for this battle")
			% Eigenheiten.name_von(enemy.eigenheit_aufgehoben))
	var wissen := KampfUi.element_wissen(enemy)
	var offen := enemy.element_faktoren.size() - wissen.size()
	if not enemy.element_faktoren.is_empty():
		var teile: Array[String] = []
		for eintrag in wissen:
			teile.append((Loc.pick("schwach: ", "weak: ") if eintrag[1] > 1.0 else Loc.pick("resistent: ", "resistant: "))
				+ BlockLibrary.element_block(eintrag[0]).display_name)
		if offen > 0:
			teile.append(Loc.pick("%d unentdeckt", "%d undiscovered") % offen)
		lines.append(Loc.pick("Elemente — ", "Elements — ") + ", ".join(teile))
	return "\n".join(lines)


## Held (KampfUi.party_karte): Figur in der Arena zwischen Lebens- und
## Mana-Kugel, Status und geplante Aktion („» Angriff » Wolf“) — jeder sieht
## die Pläne der anderen. Liefert das Ganze für die Gruppenreihe.
func _make_party_panel(member: Combatant) -> Control:
	var platz := Control.new()
	var karte := KampfUi.party_karte(platz, member.display_name)
	karte["hp"].max_value = member.max_hp
	karte["hp"].value = member.hp
	karte["mp"].max_value = member.max_mp
	karte["mp"].value = member.mp
	karte.erase("name")
	karte["sprite"] = platz
	_panels[member] = karte
	var figur := FigurenBau.fuer_kaempfer(member)
	figur.set_meta(&"held", true)  # steht mit dem Rücken zum Bild (KampfBuehne3D)
	_buehne.anmelden(member, platz, figur, member.is_alive)
	return karte["spalte"]


func _refresh_all() -> void:
	if _resolving:
		_info_label.text = Loc.pick("Runde %d", "Round %d") % battle.round_number
	else:
		_info_label.text = Loc.pick("Befehle wählen — Runde %d",
			"Choose commands — round %d") % (battle.round_number + 1)
	_refresh_turn_bar()
	for combatant in _panels:
		var panel: Dictionary = _panels[combatant]
		panel["hp"].max_value = combatant.max_hp  # König-Schleim wächst!
		panel["hp"].value = combatant.hp
		if "schild" in panel["hp"]:
			panel["hp"].schild = int(combatant.get_status(Enums.Status.SHIELD).get("potency", 0))
		if panel.has("mp"):
			panel["mp"].value = combatant.mp
		if panel.has("name"):
			panel["name"].text = combatant.display_name
		if panel.has("schild"):
			_abwehr_zeigen(combatant, panel["schild"])
			KampfUi.stand_zeigen(panel["schild"], _stand_jetzt(combatant), combatant.stand_max,
				_taumelt_jetzt(combatant), _taumel_faktor_jetzt(combatant))
		KampfUi.regel_zeigen(panel.get("schild", panel), _regel_jetzt(combatant))
		var names: Array[String] = []
		if combatant.charge_active:
			names.append(KampfUi.laedt_text())
		for entry in combatant.statuses:
			names.append(Battle.status_label(entry, combatant))
		panel["status"].text = ", ".join(names)
		if panel.has("plan"):
			panel["plan"].text = _plan_text(combatant)
			KampfUi.aktiv_setzen(panel["root"], combatant == _active and not _resolving)
			KampfUi.karte_zeilen(panel)
		if _buehne != null and _buehne.hat(combatant):
			var ids: Array = []
			for entry in combatant.statuses:
				ids.append(int(entry["status"]))
			_buehne.status_setzen(combatant, ids if combatant.is_alive() else [])
		if panel.has("schild"):
			KampfUi.gegner_daempfen(panel, combatant.is_alive())
		else:
			panel["root"].modulate = Color.WHITE if combatant.is_alive() else UiTheme.INAKTIV


## Weiterer Körper eines großen Bosses (Zwillinge): Nur der erste trägt die ID.
func _zweiter_boss_koerper(c: Combatant) -> bool:
	return battle.regel != null and c.is_boss and c.grosser_boss == &""


## Großer Boss, zu dem dieser Boss-Körper gehört; &"" = keiner.
func _grosser_boss_von(c: Combatant) -> StringName:
	if _zweiter_boss_koerper(c) and battle.regel.boss != null:
		return battle.regel.boss.grosser_boss
	return c.grosser_boss


## Zustand der Boss-Regel, der an diesem Kämpfer steht ({} = keiner).
func _regel_jetzt(c: Combatant) -> Dictionary:
	return KampfUi.regel_stand(battle.regel_anzeige(c), c.is_alive())


## Taumelt der Boss in der Runde, um die es gerade geht? In der Befehlsphase
## ist das die kommende.
func _taumelt_jetzt(c: Combatant) -> bool:
	return c.is_alive() and (battle.taumelt(c) if _resolving else battle.taumelt_geplant(c))


## Schadensfaktor, den die Leiste eines taumelnden Bosses nennt. Nach dem letzten
## Zug bleibt bis zur Befehlsphase der Wert der Runde stehen: Die Regel hat ihre
## Schläge oder Hitze dann schon geleert.
func _taumel_faktor_jetzt(c: Combatant) -> float:
	if not _taumelt_jetzt(c):
		return Battle.TAUMEL_SCHADEN
	if not (_resolving and _active == null and _taumel_faktoren.has(c)):
		_taumel_faktoren[c] = battle.taumel_faktor(c, not _resolving)
	return _taumel_faktoren[c]


## Anzuzeigende Standfestigkeit: in genau dieser Befehlsphase schon die volle.
func _stand_jetzt(c: Combatant) -> int:
	# Nach der Taumel-Runde räumt Battle erst beim Rundenstart auf.
	if not _resolving and c.taumel_bis > 0 and c.taumel_bis <= battle.round_number:
		return c.stand_max
	return c.stand


## Zugreihenfolge-Leiste: aktueller Kämpfer (groß, Goldrahmen) und die
## nächsten Züge als Porträts — grün umrandet = Party, rot = Gegner
## (KampfUi.zug_feld).
func _refresh_turn_bar() -> void:
	if _turn_bar == null:
		return
	for child in _turn_bar.get_children():
		child.queue_free()
	var order := zugfolge()
	for i in order.size():
		var combatant := order[i]
		var is_current := i == 0 and combatant == _active and _resolving
		var slot := KampfUi.zug_feld(
			_make_sprite(combatant, KampfUi.ZUG_BILD_AKTIV if is_current else KampfUi.ZUG_BILD),
			UiTheme.HP_FILL if combatant.is_player else UiTheme.ACCENT, is_current)
		slot.tooltip_text = combatant.display_name \
			+ ("  (am Zug)" if is_current else "  (Tempo %d)" % combatant.effective_speed())
		_turn_bar.add_child(slot)
		if is_current and order.size() > 1:
			var arrow := Label.new()
			arrow.text = "›"
			arrow.modulate = UiTheme.BLASS
			_turn_bar.add_child(arrow)


## Zugfolge für Leiste, Co-op-Gäste und KI-Brücke. Befehlsphase: Vorschau
## der kommenden Runde mit den Plänen (Flinkheit/Wucht). Während der Runde:
## wer handelt, dann der Rest DIESER Runde. Alle lebenden Kämpfer passen
## hinein (Spieltest 2026-10-23: bei 7 abgeschnitten, Wählender doppelt), dazu
## die zweiten Züge einer Boss-Regel.
func zugfolge() -> Array[Combatant]:
	var order: Array[Combatant] = []
	if battle.is_over:
		return order
	var alle := battle.players.size() + battle.enemies.size()
	if battle.regel != null:
		alle += battle.regel.zusatzzuege(true).size()
	if _resolving:
		if _active != null and _active.is_alive():
			order.append(_active)
		order.append_array(battle.upcoming_turns(alle, true))
	else:
		order.append_array(battle.upcoming_turns(alle, false, _plan_vorrang()))
	return order


## Flinkheit (+1) / Wucht (−1) der schon gewählten Skills — für die Vorschau.
func _plan_vorrang() -> Dictionary:
	var ergebnis := {}
	for member in _plans:
		var plan: Dictionary = _plans[member]
		if String(plan.get("kind", "")) == "skill" and plan.get("skill") != null:
			ergebnis[member] = (plan["skill"] as Skill).zeit_vorrang()
	return ergebnis


func _on_log(text: String) -> void:
	KampfUi.log_zeile(_log_label, text)
	# Co-op: Mitkämpfer lesen dasselbe Kampflog live mit.
	_send_fighters("blog", {"line": text})
	# KI-Brücke (nur mit Startschalter --ki aktiv) liest ebenfalls mit.
	var ki := get_node_or_null(^"/root/KiBruecke")
	if ki != null:
		ki.melden(text)


## Kampf-Effekte einer Aktion abspielen (Projektile, Einschläge, Popups) —
## danach erst die Zahlen. Co-op-Mitkämpfer bekommen dieselben Ereignisse.
func _effekte_abspielen() -> void:
	_zahl_ziele.clear()
	_tick_merkmale.clear()
	if _fx_puffer.is_empty() or _buehne == null:
		return
	var ereignisse := _fx_puffer.duplicate()
	_fx_puffer.clear()
	for e: Dictionary in ereignisse:
		if e.get("art") == &"zahl" and e.get("an") != null:
			_zahl_ziele[e.get("an")] = true
		elif e.get("art") == &"dot" and e.get("an") != null:
			_tick_merkmale[e.get("an")] = KampfEffekte.dot_merkmale(e)
	_effekt_klang = true
	var netz: Array = []
	for e: Dictionary in ereignisse:
		# Krits: Ruck + Hit-Stop spielt KampfEffekte beim Einschlag.
		if e.get("art") == &"phase":
			KampfUi.phasen_auftritt(self, _buehne, e.get("an"), int(e.get("phase", 2)))
		var kopie := e.duplicate()
		kopie["art"] = String(e.get("art", ""))
		kopie["von"] = int(_net_ids.get(e.get("von"), -1)) if e.get("von") != null else -1
		kopie["an"] = int(_net_ids.get(e.get("an"), -1)) if e.get("an") != null else -1
		netz.append(kopie)
	_send_fighters("fx", {"e": netz})
	await _buehne.effekte.abspielen(ereignisse, _ort_fuer)


## Wo steht ein Kämpfer? Gegner: 3D-Figur der Arena · Helden: Party-Karte.
func _ort_fuer(combatant: Variant) -> Variant:
	if combatant == null or not _panels.has(combatant):
		return null
	if _buehne.hat(combatant):
		var mitte: Variant = _buehne.figur_mitte(combatant)
		return {"welt": mitte, "schluessel": combatant} if mitte != null else null
	var karte: Control = _panels[combatant]["root"]
	return {"rect": karte.get_global_rect(), "karte": karte}


## Element traf Schwäche/Resistenz: Wissen merken, Chips + Tooltips aller
## Gegner desselben Typs aktualisieren (auch beim Co-op-Gast).
func _on_element_reaktion(target: Combatant, element: Enums.Element, _faktor: float) -> void:
	if target.is_player or not GameState.entdecke_element(target.wissens_schluessel(), element):
		return
	for combatant in _panels:
		if _panels[combatant].has("wissen") \
				and combatant.wissens_schluessel() == target.wissens_schluessel():
			KampfUi.wissen_chips(_panels[combatant]["wissen"], KampfUi.element_wissen(combatant))
			KampfUi.schild_chips(_panels[combatant]["schild"])
			_panels[combatant]["root"].tooltip_text = _enemy_tooltip(combatant)
	_broadcast_state()


## Gegner, deren Eigenheit für Händler-Aufträge schon gezählt wurde.
var _eigenheit_gezaehlt: Dictionary = {}


## Eine Gegner-Eigenheit hat gewirkt: beim ersten Mal ins Bestiarium.
func _on_eigenheit(gegner: Combatant, eigenheit: StringName) -> void:
	# Händler-Auftrag „Eigenheit auslösen“: zählt je Gegner einmal pro Kampf.
	if not _dungeon_context.is_empty() and not _eigenheit_gezaehlt.has(gegner):
		_eigenheit_gezaehlt[gegner] = true
		GameState.note_eigenheit(eigenheit)
	_eigenheit_entdecken(gegner, eigenheit)


## Bestiarium-Eintrag, auch beim Aufheben einer Eigenheit (das zählt nicht für
## Aufträge).
func _eigenheit_entdecken(gegner: Combatant, eigenheit: StringName) -> void:
	if not GameState.entdecke_eigenheit(String(gegner.archetype_id)):
		return
	KampfUi.banner(self, Loc.pick("Eigenheit entdeckt: %s", "Trait discovered: %s")
		% Eigenheiten.name_von(eigenheit), UiTheme.GOLD, &"seltener_fund")
	for c in _panels:
		if not c.is_player and c.archetype_id == gegner.archetype_id:
			_panels[c]["root"].tooltip_text = _enemy_tooltip(c)


## Diebe mit Beute (Eigenheit „Taschendieb“): das Gold ist weg.
func _diebesgold_abziehen() -> int:
	if _dungeon_context.is_empty():
		return 0
	var weg := battle.gestohlenes_gold(GameState.gold)
	GameState.gold -= weg
	return weg


## Beschwörung erscheint mitten im Kampf » Panel dynamisch anlegen.
## Sonderregel Manaflut: gilt auch für später erscheinende Kämpfer.
var _mana_faktor := 1.0


func _on_combatant_added(combatant: Combatant) -> void:
	combatant.kosten_mult = _mana_faktor
	_assign_net_id(combatant)
	Sonderregeln.polaritaet_anwenden(_regel_karte(), combatant)
	if combatant.is_player:
		_party_row.add_child(_make_party_panel(combatant))
	else:
		_gegner_einreihen(combatant)
	_refresh_all()
	_broadcast_state()


func _on_combatant_removed(combatant: Combatant) -> void:
	# 3D-Figur abmelden, bevor ihr Platzhalter mit dem Panel freigegeben wird.
	if _buehne != null:
		_buehne.abmelden(combatant)
	if _panels.has(combatant):
		_panels[combatant].get("spalte", _panels[combatant]["root"]).queue_free()
		_panels.erase(combatant)
	_enemy_buttons.erase(combatant)


func _ignore_mouse_recursive(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		if child is Control:
			_ignore_mouse_recursive(child)


## Kleines Bild des Kämpfers (Zugleiste, Party-Panel): aus der 3D-Figur
## gerendertes Porträt; Fallback: farbiges Rechteck.
static func _make_sprite(combatant: Combatant, size: int) -> Control:
	var node: Control
	var tex: Texture2D = combatant.sprite
	if _studio != null and is_instance_valid(_studio):
		tex = _studio.textur(FigurenBau.schluessel_fuer(combatant),
			func() -> Node3D: return FigurenBau.fuer_kaempfer(combatant))
	if tex != null:
		var rect := TextureRect.new()
		rect.texture = tex
		rect.custom_minimum_size = Vector2(size, size)
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		node = rect
	else:
		var fallback := ColorRect.new()
		fallback.custom_minimum_size = Vector2(size, size)
		fallback.color = _placeholder_color(combatant.display_name)
		node = fallback
	# Pivot mittig, damit Puls-/Wackel-Animationen nicht aus der Ecke wachsen.
	node.pivot_offset = Vector2(size, size) * 0.5
	return node


static func _placeholder_color(name: String) -> Color:
	return Color.from_hsv(float(absi(hash(name)) % 360) / 360.0, 0.55, 0.85)


# --- Kampf-Animationen -----------------------------------------------------------
# Rein visuell auf Basis eines HP-Vorher/Nachher-Vergleichs — Battle bleibt
# UI-frei. Tweens auf "scale"/"rotation" statt "position", weil Container
# (CenterContainer/HBoxContainer) die Position kontrollierter Kinder sonst
# beim nächsten Sortierdurchlauf zurücksetzen würden.

func _snapshot_hp() -> Dictionary:
	var snap := {}
	for combatant in _panels:
		snap[combatant] = combatant.hp
	return snap


func _animate_hp_changes(before: Dictionary) -> void:
	var any_damage := false
	var any_heal := false
	for combatant in _panels:
		if not before.has(combatant):
			continue
		var diff: int = combatant.hp - before[combatant]
		if diff == 0:
			continue
		any_damage = any_damage or diff < 0
		any_heal = any_heal or diff > 0
		if diff > 0 or not _zahl_ziele.has(combatant):
			_spawn_floating_number(combatant, diff)
		# Der Boss fällt mit eigener Inszenierung (Klang, Effekte: die Bühne).
		var boss_tod := _buehne != null and _buehne.stirbt_als_boss(combatant)
		if combatant.hp <= 0 and before[combatant] > 0 and not boss_tod:
			Sfx.play(&"gegner_besiegt" if not combatant.is_player else &"tod")
			# Chronik: gefallene eigene Helden (Dungeon-Kämpfe).
			if combatant.is_player and not combatant.is_summon \
					and not combatant.has_meta(&"guest_peer") and not _dungeon_context.is_empty():
				GameState.chronik_add("helden_gefallen")
		elif combatant.hp > 0 and before[combatant] <= 0:
			Sfx.play(&"wiederbelebung")
		# Gefallen: Die 3D-Figur zerplatzt.
		if combatant.hp <= 0 and before[combatant] > 0 and _buehne != null and not boss_tod \
				and not combatant.is_player:
			_buehne.zerplatzen(combatant)
		_flash_sprite(combatant, diff > 0)
		if diff < 0:
			_shake_sprite(combatant)
	# Ein Klang pro Animations-Schub (nicht pro Ziel — Flächenskills!) —
	# nur wenn die Kampf-Effekte nicht schon ihren eigenen Klang hatten.
	if not _effekt_klang:
		if any_damage:
			Sfx.play(&"treffer")
		if any_heal:
			Sfx.play(&"heilung")
	_effekt_klang = false


## Kurzer Skalierungs-Puls, wenn ein Kämpfer eine Aktion ausführt.
func _pulse_sprite(combatant: Combatant) -> void:
	if not _panels.has(combatant):
		return
	var sprite: Control = _panels[combatant]["sprite"]
	var tween := create_tween()
	tween.tween_property(sprite, "scale", Vector2(1.25, 1.25), 0.08)
	tween.tween_property(sprite, "scale", Vector2.ONE, 0.14)


## Kurzes Wackeln (Rotation statt Position — containersicher) bei Treffern:
## Die 3D-Figur taumelt mit ihrem Platzhalter, das Porträt auf der Karte
## wackelt. Wie der Kamerastoß nur mit Settings.bildschirm_wackeln.
func _shake_sprite(combatant: Combatant) -> void:
	if not _panels.has(combatant) or not Settings.bildschirm_wackeln:
		return
	var sprite: Control = _panels[combatant]["sprite"]
	var tween := create_tween()
	tween.tween_property(sprite, "rotation", deg_to_rad(10), 0.04)
	tween.tween_property(sprite, "rotation", deg_to_rad(-10), 0.05)
	tween.tween_property(sprite, "rotation", 0.0, 0.05)


## Rot-/Grünblitz als kurzlebiges Overlay über dem Sprite.
func _flash_sprite(combatant: Combatant, is_heal: bool) -> void:
	if not _panels.has(combatant):
		return
	if _buehne != null and _buehne.hat(combatant):
		_buehne.blitz(combatant, is_heal)  # 3D-Figur leuchtet statt Rechteck-Overlay
		return
	var sprite: Control = _panels[combatant]["sprite"]
	var overlay := ColorRect.new()
	overlay.color = Color(UiTheme.GUT, 0.55) if is_heal else Color(UiTheme.ACCENT, 0.55)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	sprite.add_child(overlay)
	var tween := create_tween()
	tween.tween_property(overlay, "modulate:a", 0.0, 0.3)
	tween.tween_callback(overlay.queue_free)


## Aufsteigende Schadens-/Heilzahl über dem betroffenen Kämpfer — dieselbe
## Schrift wie die Treffer-Zahlen der Kampf-Effekte (KampfEffekte.zahl_stil):
## Heilung grün mit „+“, Brand/Gift/Blutung in ihrer Farbe.
func _spawn_floating_number(combatant: Combatant, diff: int) -> void:
	if not _panels.has(combatant):
		return
	var sprite: Control = _panels[combatant]["sprite"]
	var merkmale: Dictionary = {"heilt": true} if diff > 0 else _tick_merkmale.get(combatant, {})
	var label := KampfEffekte.zahl_label(KampfEffekte.zahl_stil(absi(diff), merkmale))
	label.z_index = 44
	add_child(label)
	label.reset_size()
	label.pivot_offset = label.size * 0.5
	var start := sprite.get_global_rect().position + Vector2(sprite.size.x * 0.5 - label.size.x * 0.5, -10)
	label.global_position = start
	label.scale = Vector2.ONE * 0.5
	var tween := create_tween()
	tween.tween_property(label, "scale", Vector2.ONE * 1.2, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.08)
	tween.set_parallel(true)
	tween.tween_property(label, "global_position", start + Vector2(0, -40), 0.75)
	tween.tween_property(label, "modulate:a", 0.0, 0.75).set_delay(0.3)
	tween.chain().tween_callback(label.queue_free)


## Gast-Held eines Co-op-Mitspielers im Kampf (für seinen XP-Anteil).
func _gast_held(peer_id: int) -> Combatant:
	for member in _fighting_party:
		if member.has_meta(&"guest_peer") and int(member.get_meta(&"guest_peer")) == peer_id:
			return member
	return null


## Verteidigung eines Gegners als Minderung gegen die eigene Party (Ø-Level):
## „Rüstung −17 % · Magie −6 %“ — Rüstungsriss, Durchschlag und Haltungs-
## wechsel sind so direkt ablesbar. In Teilen (für das Schild des Gegners):
## "ruestung", "magie" und "luecke" — die Schadensart, die am besten durch die
## Rüstung geht (leer, wenn alle etwa gleich gut treffen).
static func abwehr_werte(gegner: Combatant) -> Dictionary:
	return KampfUi.abwehr_texte(abwehr_zahlen(gegner))


## Dieselbe Abwehr in Zahlen (Minderung in Prozent), auch für Co-op-Gäste: je
## Schadensart zeigt die Rüstungsklasse, was durchgeht. "hieb", die kleinste und
## größte Minderung ("tief", "hoch"), die Arten mit der kleinsten, "magie".
static func abwehr_zahlen(gegner: Combatant) -> Dictionary:
	var level := maxi(1, roundi(GameState.average_party_level()))
	var werte := {}
	for art in [Enums.PhysicalSubtype.SLASH, Enums.PhysicalSubtype.PIERCE, Enums.PhysicalSubtype.BLUNT]:
		werte[art] = roundi(100.0 * Combatant.minderung(gegner.armor_against(art), level))
	var tief: int = werte.values().min()
	var arten: Array = werte.keys().filter(func(art: int) -> bool: return werte[art] == tief)
	return {"hieb": werte[Enums.PhysicalSubtype.SLASH], "tief": tief, "hoch": werte.values().max(), "arten": arten,
		"magie": roundi(100.0 * Combatant.minderung(gegner.total_magic_resist(), level))}


## Dieselben Werte als Text für den Gegner-Tooltip:
## „Rüstung −4 bis −8 % (Stich ▲)“ und darunter „Magie −17 %“.
static func abwehr_text(gegner: Combatant) -> String:
	return KampfUi.abwehr_tooltip(abwehr_werte(gegner))


## Eigenheit des Bosses (fürs Boss-Banner, rein beschreibend).
const BOSS_HINWEISE := {
	&"wut": ["Wut: je weniger HP, desto härter schlägt er zu", "Rage: the lower its HP, the harder it hits"],
	&"steinpanzer": ["Steinpanzer: der erste stumpfe Treffer sprengt ihn", "Stone armor: the first blunt hit shatters it"],
	&"regeneration": ["Regeneration: Brand oder Gift stoppen sie", "Regeneration: burn or poison stop it"],
	&"adds": ["Ruft Verstärkung — bei 66 % und 33 % HP", "Calls reinforcements — at 66% and 33% HP"],
	&"haltung": ["Haltungswechsel: mal physisch, mal magisch verwundbar", "Stance shift: vulnerable to physical, then magic"],
	&"verschlingen": ["Verschlingt Schleime und wächst daran", "Devours slimes and grows stronger"],
}


## Boss-Auftritt: Licht und Beben der Bühne, dazu das Banner mit Name und
## Eigenheit (Lutz: der Bosskampf soll sich wie der Höhepunkt anfühlen). Große
## Bosse zeigen Titel und Regel, und die Befehlsphase wartet auf sie. Stehen
## mehrere Boss-Körper da (Zwillinge), gilt der Auftritt dem ersten.
func _boss_auftritt() -> void:
	var boss: Combatant = null
	for foe in battle.enemies:
		if foe.is_boss:
			boss = foe
			break
	if boss == null:
		return
	if GrosseBosse.gibt_es(boss.grosser_boss):
		# Tests und headless warten nicht (wie die Blende).
		_auftritt_laeuft = not Blende.sofort
		_auftritt_banner = KampfUi.grosser_auftritt(self, boss.grosser_boss, _buehne, _auftritt_laeuft)
		if _auftritt_laeuft:
			_auftritt_abwarten()
	else:
		_boss_banner_zeigen(boss)
	Sfx.play(&"boss_auftritt")
	# Figuren-Positionen stehen erst nach dem ersten Layout fest.
	for i in 3:
		await get_tree().process_frame
	if is_inside_tree() and _buehne != null:
		_buehne.boss_intro(boss)


func _boss_banner_zeigen(boss: Combatant) -> void:
	var hinweise: Array[String] = []
	if BOSS_HINWEISE.has(boss.boss_signature):
		hinweise.append(Loc.pick(BOSS_HINWEISE[boss.boss_signature][0], BOSS_HINWEISE[boss.boss_signature][1]))
	if boss.level >= Battle.BANNWELLE_AB_STUFE:
		hinweise.append(Loc.pick("Bannwelle: hebt aufgebaute Stärkungen auf (Konzentration bleibt)",
			"Disruptive wave: dispels built-up buffs (focus stays)"))
	for aura in boss.get_meta(&"auren", []):
		hinweise.append(Loc.pick("%s: stärkt seine Gruppe", "%s: empowers its group") % aura[2])
	# Name ohne Modifikator-Liste — die stehen als Hinweis darunter.
	var boss_name := boss.display_name.trim_prefix("Boss: ").get_slice(" [", 0)
	KampfUi.boss_banner(self, boss_name, "\n".join(hinweise), _buehne)


func _auftritt_abwarten() -> void:
	await KampfUi.auftritt_abwarten(_auftritt_banner)
	if is_inside_tree():
		_auftritt_beenden()


## Auftritt vorbei: Banner weg, das eigene Befehlsmenü öffnet. Der Druck, der
## ihn beendet hat, soll dort nicht gleich bestätigen.
func _auftritt_beenden() -> void:
	if not _auftritt_laeuft:
		return
	_auftritt_laeuft = false
	KampfUi.boss_banner_ende(_auftritt_banner, _buehne)
	_auftritt_banner = null
	_bestaetigen_gesperrt_bis = Time.get_ticks_msec() + BESTAETIGEN_SPERRE_MS
	auftritt_fertig.emit()  # ohne Gäste beginnt damit die Befehlsphase (_ready)
	if _active == null and not _pending_local.is_empty():
		_show_next_local()
	_kampf_hinweis()
