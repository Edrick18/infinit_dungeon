extends Control
## Co-op-Kampfansicht des GASTES: Der Host rechnet den Kampf, hier wählt der
## Mitspieler die Aktion seines EIGENEN Helden (Kommandophase) und verfolgt
## die Runde live — Zustand ("bstate"), Kampflog ("blog") und die geplanten
## Aktionen aller ("cmd_update") kommen vom Host. Kein Item-Zugriff: die
## Vorräte gehören dem Host.

const DUNGEON_SCENE := "res://scenes/dungeon/dungeon_scene.tscn"
const MAIN_SCENE := "res://scenes/main.tscn"

var _units := {}    ## Netz-ID » letzter Unit-Zustand vom Host
var _panels := {}   ## Netz-ID » {"root", "hp", ("mp"), "status", ("plan"), ("preview")}
var _my_name := ""  ## Session-Name meines Helden beim Host
var _host_name := "?"
var _round := 1
var _my_down := false  ## eigener Held kampfunfähig » Menü zu
## Letztes Beute-Paket vom Host (kommt VOR battle_ended) — fürs Sieg-Panel.
var _last_gains: Dictionary = {}
## Zahlen des Bosskampfs vom Host (KampfUi.bilanz_zeile), ohne Boss leer.
var _bilanz: Dictionary = {}
## Das Ergebnis-Overlay (Sieg/Beute) — muss bei einem neuen Kampf weg.
var _result_overlay: Control
## Rücknahme der Tastatur-Sperre (UiTheme.fokus_einsperren) des Ergebnis-Fensters.
var _ergebnis_freigeben: Callable
## Zeiger-Gedächtnis des eigenen Helden: {"befehl", "skill" (Slot-Nummer),
## "ziel_e"/"ziel_p" (Netz-ID je Seite), "item"} der letzten Wahl. Bestimmt nur
## den Startfokus der Menüs und beginnt in jedem Kampf leer.
var _zeiger := {}
## Offene Zielwahl an einem Gegner, für die der Host die Schadensvorschau
## rechnet: Skill-Slot, ANGRIFF oder KEINE_ZIELWAHL.
var _vorschau_fuer := KEINE_ZIELWAHL
const ANGRIFF := -1
const KEINE_ZIELWAHL := -2

var _info_label: Label
var _enemy_row: HBoxContainer
var _party_row: HBoxContainer
var _action_box: VBoxContainer
var _log_label: RichTextLabel
var _turn_bar: HBoxContainer
var _buehne: KampfBuehne3D  ## 3D-Arena hinter der UI (STIL-3D.md 7c)
var _studio: PortraitStudio  ## Porträts für Zugleiste/Party
var _boss_gezeigt := false  ## der Boss-Auftritt dieses Kampfs lief schon
## Auftritt eines großen Bosses: Er hält nur das eigene Befehlsmenü zurück, nie
## den Host. Fragt der Host inzwischen nach dem Befehl, öffnet es danach.
var _auftritt_laeuft := false
var _auftritt_banner: Control
var _menue_wartet := false
## Bis dahin (ms) bestätigt nichts: Der Druck, der den Auftritt übersprungen
## hat, soll nicht gleich einen Befehl geben.
var _bestaetigen_gesperrt_bis := 0
const BESTAETIGEN_SPERRE_MS := 250


func _exit_tree() -> void:
	Settings.kampf_tempo_anwenden(false)
	var hero := Net.my_local_hero()
	if hero != null:
		hero.kosten_mult = 1.0
		hero.wandel_letzter = null  # Abwechslung gilt nur im Kampf


func _ready() -> void:
	theme = UiTheme.get_theme()
	Music.play(&"boss" if bool(GameState.coop_battle.get("is_boss", false)) else _kampf_musik())
	Settings.kampf_tempo_anwenden(true)
	_manaflut_setzen()
	var biome := Enums.Biome.FOREST
	var karte: Variant = GameState.current_run.get("card")
	if karte is DungeonCard:
		biome = karte.biome
	_buehne = KampfBuehne3D.new()
	add_child(_buehne)
	_buehne.aufbauen(DungeonWelt3D.biom_stil(biome))
	_buehne.effekte.ui = self
	_studio = PortraitStudio.new()
	add_child(_studio)
	_build_layout()
	if Net.role != Net.Role.GUEST:
		# Direktstart/Offline (z.B. Szenen-Smoke-Test): sauber zurück.
		_info_label.text = Loc.pick("Keine Co-op-Kampfdaten.", "No co-op battle data.")
		var back := Button.new()
		back.text = Loc.pick("Zurück", "Back")
		back.pressed.connect(func() -> void:
			Blende.zu(MAIN_SCENE, Blende.Art.ORT))
		_action_box.add_child(back)
		return
	_my_name = Net.my_hero_name()
	_host_name = String(GameState.coop_battle.get("host", "?"))
	_refresh_info()
	Net.message_received.connect(_on_net_message)
	Net.coop_battle_started.connect(_on_new_battle)
	Net.coop_battle_ended.connect(_on_battle_ended)
	Net.session_ended.connect(_on_session_ended)
	Net.gains_received.connect(_on_gains)
	_log(Loc.pick("Der Kampf beginnt!", "The battle begins!"))
	Sfx.play(&"kampf_start")
	# Handshake: Der Host liefert Zustand + Pläne nach und fragt ggf. sofort
	# nach unserer Aktion (alles vor dem Szenenwechsel ging ins Leere).
	Net.held_abgleichen()  # aktueller Held vor dem Kampf (gleiche Skill-Nummern)
	Net.send_to_host("cmd_ready", {})


func _refresh_info() -> void:
	_info_label.text = Loc.pick("Kampf bei %s — Runde %d", "Battle at %s's — round %d") \
		% [_host_name, _round]


# --- Nachrichten vom Host ------------------------------------------------------

func _on_net_message(_peer_id: int, type: String, data: Dictionary) -> void:
	match type:
		"bstate":
			_apply_state(data)
		"cmd_update":
			_apply_plans(data)
		"blog":
			_log(String(data.get("line", "")))
		"fx":
			_effekte(data.get("e", []))
		"cmd_phase":
			_round = int(data.get("round", _round))
			_my_name = String(data.get("you", _my_name))
			_refresh_info()
			if not _my_down:
				Sfx.play(&"zug")
			_show_command_menu()
		"vorschau":
			_vorschau_zeigen(data)


## Der Host hat einen NEUEN Kampf begonnen, während diese Ansicht noch offen
## war (z.B. Sieg-Panel): komplett zurücksetzen — sonst blieben Namen und
## Sprites des ALTEN Kampfs an den recycelten Netz-IDs kleben.
func _on_new_battle(data: Dictionary) -> void:
	if Net.my_hero_name() not in data.get("fighters", []):
		# Diesmal nicht dabei (andere Ebene) » zurück in den Dungeon.
		Blende.zu(DUNGEON_SCENE, Blende.Art.ORT)
		return
	GameState.coop_battle = data
	_host_name = String(data.get("host", "?"))
	_round = 1
	_my_down = false
	_last_gains = {}
	_bilanz = {}
	_zeiger.clear()  # die Netz-IDs des alten Kampfs gelten nicht mehr
	if _ergebnis_freigeben.is_valid():
		_ergebnis_freigeben.call()  # Tastatur-Sperre des Ergebnis-Fensters aufheben
		_ergebnis_freigeben = Callable()
	if _result_overlay != null and is_instance_valid(_result_overlay):
		_result_overlay.queue_free()
	_result_overlay = null
	_units.clear()
	_menue_wartet = false
	_auftritt_beenden()
	_boss_gezeigt = false
	_buehne.stimmung_normal()  # Boss-Stimmung des alten Kampfs zurücknehmen
	_buehne.boss_arena(&"")
	for id in _panels:
		_buehne.abmelden(id)  # Figur weg, bevor ihr Platzhalter frei wird
		_panels[id].get("spalte", _panels[id]["root"]).queue_free()
	_panels.clear()
	for child in _turn_bar.get_children():
		child.queue_free()
	_clear_actions()
	_log_label.clear()
	_log(Loc.pick("Der Kampf beginnt!", "The battle begins!"))
	_refresh_info()
	Sfx.play(&"kampf_start")
	# Direkt folgender Kampf: Musik und Tempo wie beim ersten Betreten.
	Music.play(&"boss" if bool(data.get("is_boss", false)) else _kampf_musik())
	Settings.kampf_tempo_anwenden(true)
	_manaflut_setzen()
	Net.held_abgleichen()  # aktueller Held vor dem Kampf (gleiche Skill-Nummern)
	Net.send_to_host("cmd_ready", {})


## Kampf-Track des Bioms, in dem der Gast gerade läuft.
func _kampf_musik() -> StringName:
	var karte: Variant = GameState.current_run.get("card")
	return Music.kampf_track(karte.biome if karte is DungeonCard else Enums.Biome.FOREST)


## Sonderregel Manaflut: die Kostenanzeige des eigenen Helden halbieren
## (gerechnet wird beim Host, der dieselbe Regel anwendet).
func _manaflut_setzen() -> void:
	var hero := Net.my_local_hero()
	if hero != null:
		var karte: Variant = GameState.current_run.get("card")
		hero.kosten_mult = Sonderregeln.kosten_mult(karte) if karte is DungeonCard else 1.0


## Zustand aller Kämpfer übernehmen: Panels anlegen/aktualisieren/entfernen.
func _apply_state(data: Dictionary) -> void:
	_round = maxi(_round, int(data.get("round", 0)))
	if data.get("bilanz") is Dictionary:
		_bilanz = data["bilanz"]
	_refresh_info()
	var seen := {}
	# Erst alle übernehmen: Ob ein Boss-Körper als letzter fällt (Zwillinge),
	# hängt vom neuen Stand des anderen ab.
	var alte := _units.duplicate()
	for unit: Dictionary in data.get("units", []):
		_units[int(unit.get("id", -1))] = unit
	for unit_variant in data.get("units", []):
		var unit: Dictionary = unit_variant
		var id := int(unit.get("id", -1))
		seen[id] = true
		# Sicherheitsnetz: gleiche ID, anderer Kämpfer » Panel neu bauen
		# (Schleim-Stapeln etc. ersetzen Kämpfer mitten im Kampf). Ein Gegner
		# derselben Art, der nur anders heißt (aufgehobene Gruppen-Rolle),
		# behält sein Panel: nur der Name wechselt.
		var vorher: Dictionary = alte.get(id, {})
		if _panels.has(id) and String(vorher.get("name", "")) != String(unit.get("name", "")):
			if _panels[id].has("schild") and String(vorher.get("arch", "")) == String(unit.get("arch", "")) \
					and not String(unit.get("arch", "")).is_empty():
				(_panels[id]["schild"]["name"] as Label).text = _anzeige_name(unit)
			else:
				_panels[id].get("spalte", _panels[id]["root"]).queue_free()
				_panels.erase(id)
		var war_lebendig := bool(vorher.get("alive", true))
		# Chronik: der eigene Held ist gefallen.
		if war_lebendig and not bool(unit.get("alive", true)) and String(unit.get("side", "")) == "p" \
				and String(unit.get("name", "")) == _my_name:
			GameState.chronik_add("helden_gefallen")
		if not _panels.has(id):
			_make_panel(unit)
		if _buehne.hat(id):
			var lebt := bool(unit.get("alive", true))
			_buehne.status_setzen(id, unit.get("sid", []) if lebt else [])
			# Der Boss fällt mit eigener Inszenierung (Klang, Effekte: die Bühne).
			if war_lebendig and not lebt and not _buehne.stirbt_als_boss(id) \
					and String(unit.get("side", "e")) != "p":
				_buehne.zerplatzen(id)
		var panel: Dictionary = _panels[id]
		panel["hp"].max_value = maxi(1, int(unit.get("maxhp", 1)))
		panel["hp"].value = int(unit.get("hp", 0))
		if "schild" in panel["hp"]:
			panel["hp"].schild = int(unit.get("sh", 0))
		if panel.has("mp"):
			panel["mp"].max_value = maxi(1, int(unit.get("maxmp", 1)))
			panel["mp"].value = int(unit.get("mp", 0))
		var status_names: Array = unit.get("st", [])
		if KampfUi.wahr(unit.get("laedt")):
			status_names = [KampfUi.laedt_text()] + status_names
		panel["status"].text = ", ".join(status_names)
		KampfUi.regel_zeigen(panel.get("schild", panel), KampfUi.regel_lesen(unit.get("regel")))
		if panel.has("schild"):
			KampfUi.stand_zeigen(panel["schild"], int(unit.get("stand", 0)),
				int(unit.get("stand_max", 0)), bool(unit.get("taumelt", false)),
				KampfUi.taumel_faktor_lesen(unit.get("taumel_faktor")))
			_abwehr_zeigen(panel, unit)
		if panel.has("plan"):
			KampfUi.karte_zeilen(panel)
		# Element-Wissen des Hosts (▲ schwach · ▼ resistent) — nur bei Änderung neu.
		if panel.has("wissen") and str(unit.get("sw", [])) != panel["sw"]:
			panel["sw"] = str(unit.get("sw", []))
			# Was der Host entdeckt, kennt der Gast danach auch (eigener Spielstand).
			var schluessel := String(unit.get("wk", ""))
			if not schluessel.is_empty():
				for eintrag in unit.get("sw", []):
					GameState.entdecke_element(schluessel, int(eintrag[0]))
			KampfUi.wissen_chips(panel["wissen"], unit.get("sw", []))
			KampfUi.schild_chips(panel["schild"])
		if panel.has("schild"):
			KampfUi.gegner_daempfen(panel, bool(unit.get("alive", true)))
		else:
			panel["root"].modulate = Color.WHITE if bool(unit.get("alive", true)) else UiTheme.INAKTIV
	for id in _panels.keys():
		if not seen.has(id):
			_buehne.abmelden(id)
			_panels[id].get("spalte", _panels[id]["root"]).queue_free()
			_panels.erase(id)
			_units.erase(id)
	var am_zug := int(data.get("active", -1))
	_apply_order(data.get("order", []), am_zug)
	if am_zug >= 0 and _auftritt_laeuft:
		# Die Runde läuft schon (der Host hat für den eigenen Helden gewählt).
		_menue_wartet = false
		_auftritt_beenden()
	_boss_stimmung()
	# Eigener Held gefallen: Menü schließen — die anderen kämpfen weiter.
	var mine := _my_unit()
	if not mine.is_empty():
		Wandel.gedaechtnis_setzen(Net.my_local_hero(), int(mine.get("wl", -1)))  # Abwechslung: Kosten wie beim Host
		if not bool(mine.get("alive", true)):
			if not _my_down:
				_my_down = true
				_clear_actions()
				var head := Label.new()
				head.text = Loc.pick("Dein Held ist kampfunfähig —\ndie anderen kämpfen weiter.",
					"Your hero is down —\nthe others fight on.")
				head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_action_box.add_child(head)
		else:
			_my_down = false


## Zugreihenfolge-Leiste wie beim Host: aktueller Kämpfer (gelb), dann die
## nächsten — grün umrandet = Party, rot = Gegner.
func _apply_order(order: Array, active_id: int) -> void:
	for child in _turn_bar.get_children():
		child.queue_free()
	var first := true
	for id_variant in order:
		var id := int(id_variant)
		if not _units.has(id):
			continue
		var unit: Dictionary = _units[id]
		var is_current := first and id == active_id
		var slot := KampfUi.zug_feld(
			_unit_sprite(unit, KampfUi.ZUG_BILD_AKTIV if is_current else KampfUi.ZUG_BILD),
			UiTheme.HP_FILL if String(unit.get("side", "")) == "p" else UiTheme.ACCENT, is_current)
		slot.tooltip_text = _anzeige_name(unit) \
			+ (Loc.pick("  (am Zug)", "  (acting)") if is_current else "")
		_turn_bar.add_child(slot)
		first = false
	for id in _panels:
		if _panels[id].has("plan"):
			KampfUi.aktiv_setzen(_panels[id]["root"], id == active_id)


func _apply_plans(data: Dictionary) -> void:
	for plan_variant in data.get("plans", []):
		var plan: Dictionary = plan_variant
		var id := int(plan.get("id", -1))
		if _panels.has(id) and _panels[id].has("plan"):
			_panels[id]["plan"].text = String(plan.get("text", ""))
			KampfUi.karte_zeilen(_panels[id])


func _on_battle_ended(data: Dictionary) -> void:
	_menue_wartet = false
	_auftritt_beenden()
	_clear_actions()
	var victory := bool(data.get("victory", false))
	var fled := bool(data.get("fled", false))
	Settings.kampf_tempo_anwenden(false)
	if fled:
		Sfx.play(&"flucht")

	# Ergebnis-Panel wie beim Host: Ausgang + Beute + Level-Up-Punkte.
	# Ergebnisfenster der Bildschirm-Vorlage (wie beim Host).
	var fenster := Bildschirm.fenster(self)
	var center: CenterContainer = fenster["mitte"]
	_result_overlay = center
	center.z_index = KampfUi.ERGEBNIS_EBENE  # über Schadenszahlen und Bannern
	var panel: PanelContainer = fenster["tafel"]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.FENSTER_ABSTAND)
	panel.add_child(box)

	var levels := 0  # Aufstiege des eigenen Helden (seine Karte leuchtet auf)
	var fund_zeilen: Array[BeuteZeile] = []  ## anwählbare Funde
	var titel := Loc.pick("Niederlage …", "Defeat …")
	if fled:
		titel = Loc.pick("Geflohen!", "Fled!")
	elif victory:
		titel = Loc.pick("Sieg!", "Victory!")
	box.add_child(Bildschirm.fenster_titel(titel))
	# Niederlage als Gast: Der Lauf gehört dem Host, sein einziger Weg führt in
	# die Stadt und beendet ihn. Die Pakete früherer Siege liegen schon im
	# eigenen Spielstand.
	if not victory and not fled:
		var bilanz_label := KampfUi.bilanz_zeile(_bilanz)
		if bilanz_label != null:
			box.add_child(bilanz_label)
		var bleibt := Label.new()
		bleibt.text = Loc.pick("Der Besuch endet, wenn der Host in die Stadt zurückkehrt. XP und Beute bleiben.",
			"The visit ends when the host returns to town. XP and loot are kept.")
		bleibt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bleibt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(bleibt)

	# Beute-Übersicht: das Paket, das der Host für DEINEN Helden geschnürt
	# hat — es liegt bereits im eigenen Spielstand.
	if victory and not _last_gains.is_empty():
		var erstsieg: Variant = _last_gains.get("erstsieg")
		if erstsieg is Dictionary:
			for eintrag: Array in KampfUi.erstsieg_zeilen(erstsieg):
				box.add_child(eintrag[0])
			# Der erste Sieg bringt immer auch die erste Essenz.
			box.add_child(KampfUi.essenz_zeile(StringName(String(erstsieg["id"]))))
		var xp_gold := Label.new()
		xp_gold.text = "+%d XP   ·   +%d Gold" % [int(_last_gains.get("xp", 0)),
			int(_last_gains.get("gold", 0))]
		xp_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(xp_gold)
		if int(_last_gains.get("blitz", 0)) > 0:
			box.add_child(KampfUi.blitzsieg_zeile(int(_last_gains["blitz"]),
				int(_last_gains.get("blitz_runde", 1))))
		if int(_last_gains.get("ueberschuss", 0)) > 0:
			box.add_child(KampfUi.ueberschuss_zeile(int(_last_gains["ueberschuss"]),
				int(_last_gains.get("ueberschuss_gold", 0))))
		var marken: Array = _last_gains.get("marken", [])
		var funde: Array = _last_gains.get("items", [])
		for i in funde.size():
			var item := ItemInstance.from_dict(funde[i])
			if item == null:
				continue
			var item_label := Label.new()
			item_label.text = "%s (%s)" % [item.get_display_name(),
				LootGenerator.rarity_name(item.rarity)]
			item_label.modulate = LootGenerator.RARITY_COLORS[item.rarity]
			item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var zeile := BeuteZeile.bauen(item, _studio, panel)
			box.add_child(zeile)
			zeile.inhalt.add_child(item_label)
			if i < marken.size():
				zeile.marken_zeigen(marken[i])
			fund_zeilen.append(zeile)
		if not fund_zeilen.is_empty():
			box.add_child(KampfUi.anlegen_zeile())
		if int(_last_gains.get("verkauft_anzahl", 0)) > 0:
			box.add_child(KampfUi.verkauft_zeile(int(_last_gains["verkauft_anzahl"]),
				int(_last_gains.get("verkauft_gold", 0))))
		var wartend := int(_last_gains.get("items_wartend", 0))
		if wartend > 0:
			var wartend_label := Label.new()
			wartend_label.text = Loc.pick("Taschen voll (%d/%d): %d Gegenstände warten",
				"Bags full (%d/%d): %d items waiting") \
				% [GameState.inventory.size(), GameState.TASCHEN_LIMIT, wartend]
			wartend_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(wartend_label)
		var mats: Dictionary = _last_gains.get("materials", {})
		for id_str in mats:
			var mat_label := Label.new()
			mat_label.text = "+%d %s" % [int(mats[id_str]),
				MaterialLibrary.display_name(StringName(id_str))]
			mat_label.modulate = UiTheme.WERKSTOFF
			mat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(mat_label)
		if _last_gains.has("neuer_einstieg"):
			var einstieg_label := Label.new()
			einstieg_label.text = Loc.pick("Einstieg bis Ebene %d möglich.",
				"Entry up to floor %d available.") % int(_last_gains["neuer_einstieg"])
			einstieg_label.modulate = UiTheme.GUT
			einstieg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(einstieg_label)
		levels = int(_last_gains.get("levels_gained", 0))
		var local_hero := Net.my_local_hero()
		if levels > 0:
			var level := int(_last_gains.get("hero_level", 1))
			box.add_child(KampfUi.aufstieg_zeile(_my_name, level,
				levels * (local_hero.stat_points_per_level() if local_hero != null else Combatant.POINTS_PER_LEVEL),
				Combatant.skill_punkte_bis(level) - Combatant.skill_punkte_bis(level - levels)))
		# Statuspunkte DIREKT hier verteilen — ohne dass im Dungeon des
		# Hosts der nächste Gegner dazwischenfunkt.
		var hero := Net.my_local_hero()
		if hero != null and hero.stat_points > 0:
			box.add_child(KampfUi.punkte_knopf(panel, box, hero))

	# Viel Beute: Liste mit Höchsthöhe, der Knopf darunter bleibt im Bild.
	if box.get_child_count() > 1:
		Bildschirm.liste_einbauen(box)
	var back := Button.new()
	back.text = Loc.pick("Zurück in den Dungeon", "Back to the dungeon")
	back.pressed.connect(func() -> void:
		Blende.zu(DUNGEON_SCENE, Blende.Art.ORT))
	box.add_child(back)
	BeuteZeile.verketten(fund_zeilen, box)
	var fokus := get_viewport().gui_get_focus_owner()
	if fokus != null and not center.is_ancestor_of(fokus):
		fokus.release_focus()
	# Boss besiegt: Das Fenster wartet, bis die Bühne seinen Tod gespielt hat
	# (wie beim Host); die Beute liegt längst im eigenen Spielstand.
	if victory and _buehne.boss_tod_rest() > 0.0:
		center.visible = false
		await KampfUi.boss_tod_abwarten(_buehne, center)
		# Inzwischen ein neuer Kampf oder die Szene verlassen: Fenster ist weg.
		if not is_instance_valid(center) or center.is_queued_for_deletion() or not is_inside_tree():
			return
		center.visible = true
	KampfUi.banner_weg(self)
	if not fled:
		Music.play(&"sieg" if victory else &"niederlage", 0.25)
	if victory and not _last_gains.is_empty():
		if levels == 0:
			Sfx.play(&"erfahrung")  # ein Level-Aufstieg klingt schon selbst
		get_tree().create_timer(0.35).timeout.connect(Sfx.play.bind(&"gold"))
	_ergebnis_freigeben = UiTheme.fokus_einsperren(center)
	back.grab_focus.call_deferred()
	# Level-Up: der Klang einmal, die eigene Karte leuchtet golden auf.
	if levels > 0:
		Sfx.play(&"level_up")
		var mein := int(_my_unit().get("id", -1))
		if _panels.has(mein):
			_buehne.effekte.aufstieg((_panels[mein]["root"] as Control).get_global_rect(), center)


func _on_session_ended() -> void:
	GameState.koop_lauf_beenden()  # eigener Run (falls einer lief) zurück
	Blende.zu(MAIN_SCENE, Blende.Art.ORT)


## Beute-Paket (XP/Gold/Items/Materialien) ist im eigenen Spielstand gelandet —
## merken fürs Ergebnis-Panel (battle_ended kommt gleich danach).
func _on_gains(gains: Dictionary) -> void:
	_last_gains = gains
	_log(Loc.pick("Deine Beute: +%d XP, +%d Gold, %d Items, %d Materialien.",
		"Your loot: +%d XP, +%d gold, %d items, %d materials.") % [
		int(gains.get("xp", 0)), int(gains.get("gold", 0)),
		gains.get("items", []).size(), gains.get("materials", {}).size()])
	if int(gains.get("medaillen", 0)) > 0:
		_log(Loc.pick("+%d Mini-Medaille!", "+%d mini medal!") % int(gains["medaillen"]))
	if gains.has("neuer_einstieg"):
		_log(Loc.pick("Einstieg bis Ebene %d möglich.", "Entry up to floor %d available.")
			% int(gains["neuer_einstieg"]))


# --- Aktionswahl (Kommandophase) -------------------------------------------------

func _show_command_menu() -> void:
	if _my_down:
		return
	if _auftritt_laeuft:
		_menue_wartet = true  # _auftritt_beenden öffnet es
		return
	_clear_actions()
	var hero := Net.my_local_hero()
	var head := Label.new()
	head.text = Loc.pick("Befehl für %s", "Command for %s") % _my_name
	_action_box.add_child(head)

	# Befehl (Art der Wahl) » Knopf, für den Startfokus aus dem Zeiger-Gedächtnis.
	var knoepfe := {}
	var attack := Button.new()
	attack.text = Loc.pick("Angriff", "Attack")
	BefehlsFenster.befehl(attack, "angriff")
	attack.pressed.connect(func() -> void:
		_show_enemy_targets({"kind": "attack"}))
	_action_box.add_child(attack)
	knoepfe["attack"] = attack

	if hero != null:
		var usable := 0
		for i in mini(hero.skills.size(), hero.skill_slots()):
			if not hero.skills[i].get_sources().is_empty():
				usable += 1
		if usable > 0:
			var skills_button := Button.new()
			skills_button.text = Loc.pick("Skills (%d) »", "Skills (%d) »") % usable
			BefehlsFenster.befehl(skills_button, "skill")
			skills_button.pressed.connect(_show_skill_menu)
			_action_box.add_child(skills_button)
			knoepfe["skill"] = skills_button

	var defend := Button.new()
	defend.text = Loc.pick("Verteidigen", "Defend")
	BefehlsFenster.befehl(defend, "verteidigen")
	defend.tooltip_text = KampfUi.verteidigen_tooltip(hero)
	defend.pressed.connect(func() -> void:
		_send_pick({"kind": "defend"}))
	_action_box.add_child(defend)
	knoepfe["defend"] = defend

	var focus := Button.new()
	focus.text = Loc.pick("Konzentrieren", "Focus")
	BefehlsFenster.befehl(focus, "konzentrieren")
	focus.tooltip_text = Loc.pick(
		"Opfert den Zug: nächster Angriff +%d%% Schaden (stapelbar bis +%d%%).",
		"Sacrifices the turn: next attack +%d%% damage (stacks up to +%d%%).") \
		% [Battle.FOCUS_STEP, Battle.FOCUS_MAX] + " " + Battle.fokus_regel()
	focus.pressed.connect(func() -> void:
		_send_pick({"kind": "focus"}))
	_action_box.add_child(focus)
	knoepfe["focus"] = focus

	# Items: nur was der eigene Held trägt. Ein leeres Inventar sperrt den Befehl.
	if hero != null:
		var items := Button.new()
		items.text = Loc.pick("Items »", "Items »")
		BefehlsFenster.befehl(items, "item")
		if hero.items_gruppiert().is_empty():
			items.text = Loc.pick("Items (Inventar leer)", "Items (inventory empty)")
			items.disabled = true
		items.pressed.connect(_show_item_menu)
		_action_box.add_child(items)
		knoepfe["item"] = items

	var flee := Button.new()
	flee.text = Loc.pick("Fliehen", "Flee")
	BefehlsFenster.befehl(flee, "fliehen")
	flee.tooltip_text = Loc.pick("Geflohen wird nur, wenn alle Spieler in diesem Zug Fliehen wählen.",
		"The party only flees if every player chooses Flee this turn.")
	flee.pressed.connect(func() -> void:
		_send_pick({"kind": "flee"}))
	_action_box.add_child(flee)
	knoepfe["flee"] = flee

	# Waffenset wechseln: FREIE Aktion — der Host wechselt sofort, das Menü
	# bleibt offen (lokale Kopie zieht mit, damit die Skill-Sperren stimmen).
	if hero != null and hero.has_second_weapon_set():
		var set_swap := Button.new()
		var other_weapon: ItemInstance = hero.weapon_set_b.get(Enums.EquipSlot.WEAPON)
		set_swap.text = Loc.pick("Waffenset » %s", "Weapon set » %s") \
			% (other_weapon.get_display_name() if other_weapon != null else Loc.pick("(leer)", "(empty)"))
		BefehlsFenster.befehl(set_swap, "waffe")
		set_swap.pressed.connect(func() -> void:
			hero.swap_weapon_set()
			Net.send_to_host("cmd_swap", {})
			Sfx.play(&"bestaetigen")
			_show_command_menu())
		_action_box.add_child(set_swap)

	# Tastatur: sofort bedienbar — auf dem zuletzt gewählten Befehl, sonst „Angriff“.
	KampfUi.start_fokus([knoepfe.get(_gemerkter_befehl(hero)), attack])


## Zeiger-Gedächtnis füllen: Was zuletzt gewählt wurde, ist beim nächsten Mal
## vorgewählt (Befehl, Skill, Ziel je Seite, Item).
func _zeiger_merken(pick: Dictionary) -> void:
	_zeiger["befehl"] = String(pick.get("kind", ""))
	if pick.has("skill"):
		_zeiger["skill"] = int(pick["skill"])
	if pick.has("item"):
		_zeiger["item"] = String(pick["item"])
	if pick.has("target"):
		var seite := String(_units.get(pick["target"], {}).get("side", ""))
		_zeiger["ziel_" + seite] = pick["target"]


## Gemerkter Wert ("befehl", "skill", "ziel_e", "ziel_p", "item") — null, wenn
## nichts gemerkt ist oder „Zeiger merken“ aus ist.
func _gemerkt(schluessel: String) -> Variant:
	return _zeiger.get(schluessel) if Settings.zeiger_merken else null


## Befehl für den Startfokus der Befehlsebene. Ein gemerkter Skill oder Trank,
## der gerade nicht geht (MP, falsche Waffe, verstummt, aufgebraucht), führt
## zurück zu „Angriff“: Der Zeiger soll nie zu einer anderen Wahl führen als
## der letzten.
func _gemerkter_befehl(hero: Combatant) -> Variant:
	var befehl: Variant = _gemerkt("befehl")
	if befehl == "skill" and not _skill_waehlbar(hero, _gemerkt("skill")):
		return null
	if befehl == "item" and (hero == null or hero.item_anzahl(StringName(String(_zeiger.get("item", "")))) <= 0):
		return null
	return befehl


## Liegt die Slot-Nummer in den freien Slots und wäre der Knopf im Skill-Menü
## bedienbar? Gleiche Prüfung wie dort (KampfUi.skill_knopf), dazu Schweigen.
func _skill_waehlbar(hero: Combatant, index: Variant) -> bool:
	if hero == null or not (index is int) or index < 0 \
			or index >= mini(hero.skills.size(), hero.skill_slots()) \
			or hero.skills[index].get_sources().is_empty() or _zauber_verstummt(hero.skills[index]):
		return false
	var knopf := KampfUi.skill_knopf(hero.skills[index], hero, _my_mp(), int(_my_unit().get("hp", hero.hp)))
	var waehlbar := not knopf.disabled
	knopf.free()
	return waehlbar


## Ein verstummter Held zaubert nicht: Der Host lehnt den Zauber ab, aus dem
## Zug wird ein Basisangriff. Das Skill-Menü sperrt solche Zauber nicht — der
## Zeiger soll aber nicht von selbst auf einen führen. Die Zustände des
## eigenen Helden kommen vom Host (als Kommazahlen, daher int()).
func _zauber_verstummt(skill: Skill) -> bool:
	if not skill.has_source(Enums.SkillSource.SPELL):
		return false
	for id in _my_unit().get("sid", []):
		if int(id) == Enums.Status.SCHWEIGEN:
			return true
	return false


## Tränke aus dem Inventar des EIGENEN Helden — eingesetzt wird beim Host (an
## der Kopie des Helden), abgezogen beim Original, sobald er „item_used“
## meldet (Net).
func _show_item_menu() -> void:
	_clear_actions()
	var hero := Net.my_local_hero()
	var gruppen: Array = hero.items_gruppiert() if hero != null else []
	var head := Label.new()
	head.text = Loc.pick("Item wählen", "Choose an item")
	if gruppen.is_empty():
		head.text = Loc.pick("Inventar von %s ist leer.", "%s's inventory is empty.") % _my_name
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
		if _studio != null:
			button.icon = VorratIcons.trank(_studio, id)
			button.texture_filter = UiHolz.ICON_FILTER_KNOPF
			button.add_theme_constant_override("icon_max_width", 26)
		button.pressed.connect(_show_item_targets.bind(def))
		_action_box.add_child(button)
		if first == null:
			first = button
		if String(id) == _gemerkt("item"):
			gemerkt = button
	var back := Button.new()
	back.text = Loc.pick("« Zurück", "« Back")
	back.set_meta(&"zurueck", true)
	BefehlsFenster.befehl(back, "zurueck")
	back.pressed.connect(_show_command_menu)
	_action_box.add_child(back)
	KampfUi.start_fokus([gemerkt, first, back])


func _show_item_targets(def: ConsumableDef) -> void:
	_clear_actions()
	var head := Label.new()
	head.text = Loc.pick("%s auf wen?", "%s on whom?") % def.display_name
	_action_box.add_child(head)
	var braucht_tote := def.effect == Enums.ConsumableEffect.REVIVE
	var first: Button = null
	var gemerkt: Button = null
	for id in _units:
		var unit: Dictionary = _units[id]
		if String(unit.get("side", "")) != "p" or bool(unit.get("alive", true)) == braucht_tote:
			continue
		var button := Button.new()
		button.text = "%s (%d/%d HP)" % [String(unit.get("name", "?")),
			int(unit.get("hp", 0)), int(unit.get("maxhp", 1))]
		button.pressed.connect(func() -> void:
			_send_pick({"kind": "item", "item": String(def.id), "target": id}))
		_action_box.add_child(button)
		if first == null:
			first = button
		if id == _gemerkt("ziel_p"):
			gemerkt = button
	var back := Button.new()
	back.text = Loc.pick("« Zurück", "« Back")
	back.set_meta(&"zurueck", true)
	BefehlsFenster.befehl(back, "zurueck")
	back.pressed.connect(_show_item_menu)
	_action_box.add_child(back)
	KampfUi.start_fokus([gemerkt, first, back])


func _show_skill_menu() -> void:
	_clear_actions()
	var hero := Net.my_local_hero()
	if hero == null:
		_show_command_menu()
		return
	var head := Label.new()
	head.text = Loc.pick("Skill wählen", "Choose a skill")
	_action_box.add_child(head)
	var mp := _my_mp()
	var first_enabled: Button = null
	var gemerkt: Button = null
	for i in mini(hero.skills.size(), hero.skill_slots()):
		var skill: Skill = hero.skills[i]
		if skill.get_sources().is_empty():
			continue
		var button := KampfUi.skill_knopf(skill, hero, mp, int(_my_unit().get("hp", hero.hp)))
		button.pressed.connect(_on_skill_pressed.bind(skill, i))
		_action_box.add_child(button)
		if button.disabled:
			continue
		if first_enabled == null:
			first_enabled = button
		if i == _gemerkt("skill") and not _zauber_verstummt(skill):
			gemerkt = button
	var back := Button.new()
	back.text = Loc.pick("« Zurück", "« Back")
	back.set_meta(&"zurueck", true)
	BefehlsFenster.befehl(back, "zurueck")
	back.pressed.connect(_show_command_menu)
	_action_box.add_child(back)
	KampfUi.start_fokus([gemerkt, first_enabled, back])


func _on_skill_pressed(skill: Skill, index: int) -> void:
	match skill.get_form():
		Enums.SkillForm.SINGLE:
			_show_enemy_targets({"kind": "skill", "skill": index})
		Enums.SkillForm.ALLY:
			_show_ally_targets({"kind": "skill", "skill": index})
		_:
			_send_pick({"kind": "skill", "skill": index})


func _show_enemy_targets(base: Dictionary) -> void:
	_show_targets(base, "e", Loc.pick("Ziel wählen …", "Choose a target …"))
	_vorschau_fuer = int(base.get("skill", ANGRIFF))
	Net.send_to_host("cmd_vorschau", {"skill": _vorschau_fuer})


## Schadensvorschau des Hosts an den Gegnern zeigen. Kommt sie zu spät (andere
## Wahl, Menü zu), verfällt sie.
func _vorschau_zeigen(data: Dictionary) -> void:
	if _vorschau_fuer == KEINE_ZIELWAHL or not data.get("ziele") is Array \
			or not (data.get("skill") is float or data.get("skill") is int) or int(data["skill"]) != _vorschau_fuer:
		return
	for ziel: Variant in data["ziele"]:
		if ziel is Dictionary and (ziel.get("id") is float or ziel.get("id") is int) and _panels.has(int(ziel["id"])):
			KampfUi.vorschau_zeigen(_panels[int(ziel["id"])], KampfUi.vorschau_lesen(ziel))


func _vorschau_leeren() -> void:
	_vorschau_fuer = KEINE_ZIELWAHL
	for id in _panels:
		KampfUi.vorschau_zeigen(_panels[id], {})


func _show_ally_targets(base: Dictionary) -> void:
	_show_targets(base, "p", Loc.pick("Verbündeten wählen …", "Choose an ally …"))


func _show_targets(base: Dictionary, side: String, title: String) -> void:
	_clear_actions()
	var head := Label.new()
	head.text = title
	_action_box.add_child(head)
	var first: Button = null
	var gemerkt: Button = null
	for id in _ziel_reihenfolge(side):
		var unit: Dictionary = _units[id]
		if String(unit.get("side", "")) != side or not bool(unit.get("alive", true)):
			continue
		var button := Button.new()
		button.text = "%s (%d/%d HP)" % [_anzeige_name(unit),
			int(unit.get("hp", 0)), int(unit.get("maxhp", 1))]
		var pick := base.duplicate()
		pick["target"] = id
		button.pressed.connect(func() -> void:
			_send_pick(pick))
		_action_box.add_child(button)
		if first == null:
			first = button
		if id == _gemerkt("ziel_" + side):
			gemerkt = button
	var back := Button.new()
	back.text = Loc.pick("« Zurück", "« Back")
	back.set_meta(&"zurueck", true)
	BefehlsFenster.befehl(back, "zurueck")
	back.pressed.connect(_show_command_menu)
	_action_box.add_child(back)
	KampfUi.start_fokus([gemerkt, first, back])


## Gegner in der Reihenfolge, in der sie im Bild von links nach rechts stehen,
## Helden wie vom Host geschickt.
func _ziel_reihenfolge(side: String) -> Array:
	if side != "e":
		return _units.keys()
	var stellen := {}
	for id in _units:
		if String(_units[id].get("side", "")) == "e":
			stellen[id] = (_panels[id]["root"] as Control).get_index() if _panels.has(id) else stellen.size()
	var ids := stellen.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool: return int(stellen[a]) < int(stellen[b]))
	return ids


## Läuft vor den Knöpfen: beendet den Auftritt eines großen Bosses und
## schluckt die Bestätigen-Taste kurz danach.
func _input(event: InputEvent) -> void:
	if _auftritt_laeuft:
		if KampfUi.auftritt_abbruch(event):
			get_viewport().set_input_as_handled()
			_auftritt_beenden()
	elif event.is_action_pressed(&"ui_accept") and Time.get_ticks_msec() < _bestaetigen_gesperrt_bis:
		get_viewport().set_input_as_handled()


## Abbrechen-Taste: löst in Untermenü und Zielwahl des eigenen Helden „Zurück“
## aus. Ohne offenes Untermenü (Runde läuft, Ergebnisfenster) tut sie nichts.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel"):
		return
	var knopf := KampfUi.zurueck_knopf(_action_box)
	if knopf != null:
		get_viewport().set_input_as_handled()
		Sfx.play(&"zurueck")
		knopf.pressed.emit()


func _send_pick(pick: Dictionary) -> void:
	_zeiger_merken(pick)
	Net.send_to_host("cmd_pick", pick)
	Sfx.play(&"bestaetigen")
	_clear_actions()
	var head := Label.new()
	head.text = Loc.pick("Gewählt — warte auf die anderen …",
		"Chosen — waiting for the others …")
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_action_box.add_child(head)


# --- Helfer ----------------------------------------------------------------------

func _my_unit() -> Dictionary:
	for id in _units:
		if String(_units[id].get("name", "")) == _my_name:
			return _units[id]
	return {}


## ID des großen Bosses aus dem Zustand des Hosts; &"" = keiner.
static func _boss_id(unit: Dictionary) -> StringName:
	var boss_id := StringName(str(unit.get("gboss", "")))
	return boss_id if GrosseBosse.gibt_es(boss_id) else &""


## Name eines Kämpfers. Große Bosse und ihre weiteren Körper (Zwilling, Arm,
## Kokon) heißen in der Sprache des Gasts.
func _anzeige_name(unit: Dictionary) -> String:
	var name_text := str(unit.get("name", "?"))
	var boss_id := _boss_id(unit)
	if boss_id != &"" and name_text in (GrosseBosse.BOSSE[boss_id]["name"] as Array):
		return GrosseBosse.anzeige_name(boss_id)
	var gestalt := StringName(str(unit.get("bfig", "")))
	if name_text in (GrosseBosse.KOERPER_NAMEN.get(gestalt, []) as Array):
		return GrosseBosse.koerper_name(gestalt)
	return name_text


## Aktueller MP-Stand des eigenen Helden — aus dem Host-Zustand, nicht aus
## der lokalen Kopie (die kennt den Kampfverlauf nicht).
func _my_mp() -> int:
	return int(_my_unit().get("mp", 0))


func _log(text: String) -> void:
	if text != "":
		KampfUi.log_zeile(_log_label, text)


func _clear_actions() -> void:
	_vorschau_leeren()  # sie gehört zur Zielwahl, die hier endet
	for child in _action_box.get_children():
		child.queue_free()
	KampfUi.befehle_aufploppen(_action_box)


# --- UI-Aufbau --------------------------------------------------------------------

func _build_layout() -> void:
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

	# Zugreihenfolge-Leiste (kommt mit jedem Zustands-Paket vom Host).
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
	_enemy_row = KampfUi.gegnerreihe(24)  # passt sich der Gegnerzahl an (bis 8)
	_enemy_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	enemy_center.add_child(_enemy_row)

	var unten := KampfUi.unterer_bereich(main, enemy_center)
	_log_label = unten["log"]
	_party_row = unten["party"]
	_action_box = unten["aktionen"]
	_buehne.deckel = unten["meldung"]  # Riesen-Bosse bleiben unter dem Meldungsfenster


func _make_panel(unit: Dictionary) -> void:
	var id := int(unit.get("id", -1))
	var is_party := String(unit.get("side", "e")) == "p"
	if is_party:
		var mein := String(unit.get("name", "?")) == _my_name
		var held_platz := Control.new()
		var karte := KampfUi.party_karte(held_platz,
			String(unit.get("name", "?")) + (Loc.pick(" (du)", " (you)") if mein else ""),
			UiTheme.GOLD if mein else UiTheme.TEXT)
		karte.erase("name")
		_panels[id] = karte
		_party_row.add_child(karte["spalte"])
		var held_figur := _figur_fuer(unit)
		held_figur.set_meta(&"held", true)
		_buehne.anmelden(id, held_platz, held_figur,
			func() -> bool: return bool(_units.get(id, {}).get("alive", true)))
		return
	# Gegner: unsichtbarer Rahmen — die 3D-Figur der Arena steht dahinter. Er
	# wächst mit seinem Inhalt.
	var boss_id := _boss_id(unit)
	if boss_id != &"":
		# Erst jetzt kennt der Gast den Boss: Die Halle wird zu seiner Arena.
		_buehne.boss_arena(boss_id)
	var mit_regel := boss_id != &"" or not KampfUi.regel_lesen(unit.get("regel")).is_empty() \
		or (bool(unit.get("boss", false)) and str(unit.get("bfig", "")) != "")
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	panel.custom_minimum_size = Vector2(132, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var sprite_center := CenterContainer.new()
	box.add_child(sprite_center)
	# Platzhalter für die 3D-Figur der Arena (wie beim Host).
	var groesse := roundi(128 * float(unit.get("scale", 1.0))
		* (1.2 if bool(unit.get("boss", false)) else 1.0) * KampfUi.figur_faktor(self))
	# Unter der Figur: Schild und Status, ggf. Regel- und Wertzeile. Mit Regel
	# bleibt die Figur wie beim Host so klein, dass die Befehle darunter ins Bild
	# passen, bei niedrigem Bild jeder Boss. Sonst behält ein gewöhnlicher Boss
	# seine Größe: Ist er zu hoch, stehen die Abwehrwerte nur im Tooltip.
	var unter := 106.0 + (KampfUi.REGEL_HOEHE if mit_regel else 0)
	var mit_werten := not KampfUi.enge_hoehe(self)
	var hoechstens := KampfUi.figur_hoechstens(self, unter + (18.0 if mit_werten else 0.0))
	if mit_regel or (bool(unit.get("boss", false)) and not mit_werten):
		groesse = mini(groesse, hoechstens)
	elif groesse > hoechstens:
		mit_werten = false
	var platz := Control.new()
	platz.custom_minimum_size = Vector2(groesse, groesse)
	sprite_center.add_child(platz)
	panel.set_meta(&"figur_platz", platz)  # KampfUi.gegnerreihe_einpassen
	var luft := KampfUi.figur_luft(groesse)
	platz.set_meta(&"luft", luft.custom_minimum_size.y + 4.0)  # bis zum Schild, KampfBuehne3D
	_buehne.anmelden(id, platz, _figur_fuer(unit),
		func() -> bool: return bool(_units.get(id, {}).get("alive", true)))
	# Schild unter der Figur wie beim Host (Name, HP, Regel, entdeckte
	# Schwächen); die Abwehrwerte schickt der Host als Zahlen.
	box.add_child(luft)
	var schild := KampfUi.gegner_schild(_anzeige_name(unit), bool(unit.get("boss", false)), mit_regel)
	box.add_child(schild["root"])
	panel.set_meta(&"werte", schild["werte"])  # KampfUi.gegnerreihe_einpassen
	# Schadensvorschau der Zielwahl wie beim Host unter dem Schild, am Boss
	# darüber; auch dort, wenn die Spalte sonst nicht ins Bild passte.
	var ueber := int(unit.get("stand_max", 0)) > 0 or groesse > KampfUi.figur_hoechstens(self,
		unter + (18.0 if mit_werten else 0.0) + KampfUi.VORSCHAU_HOEHE)
	var vorschau := KampfUi.vorschau_feld(luft, box, ueber)
	var status_label := Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	status_label.add_theme_constant_override("outline_size", 4)
	status_label.add_theme_color_override("font_outline_color", Color(UiTheme.KERBE, 0.9))
	box.add_child(status_label)
	_maus_durch(box)  # den Tooltip trägt der Rahmen (_abwehr_zeigen)
	_panels[id] = {"root": panel, "hp": schild["hp"], "status": status_label, "wissen": schild["wissen"],
		"schild": schild, "sw": "", "mit_werten": mit_werten, "preview": vorschau}
	var gestalt := StringName(str(unit.get("bfig", "")))
	KampfUi.gegner_einreihen(_enemy_row, panel, gestalt,
		bool(unit.get("boss", false)) and gestalt in BossBau.ARTEN, int(unit.get("seite", 0)))


static func _maus_durch(knoten: Control) -> void:
	knoten.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for kind in knoten.get_children():
		if kind is Control:
			_maus_durch(kind)


## Abwehrwerte aus den Zahlen des Hosts: im Schild und mit der Regel eines
## großen Bosses im Tooltip. Ohne das Feld bleibt die Wertzeile verborgen,
## ebenso, wenn sie nicht ins Bild passt ("mit_werten").
func _abwehr_zeigen(panel: Dictionary, unit: Dictionary) -> void:
	var zeilen: Array[String] = [_anzeige_name(unit)]
	var boss_id := _boss_id(unit)
	if boss_id != &"":
		zeilen.append(GrosseBosse.regel_text(boss_id))
	var zahlen := KampfUi.abwehr_lesen(unit.get("abwehr"))
	if not zahlen.is_empty():
		var werte := KampfUi.abwehr_texte(zahlen)
		zeilen.append(KampfUi.abwehr_tooltip(werte))
		if panel["mit_werten"]:
			KampfUi.schild_werte(panel["schild"], werte["ruestung"], werte["magie"], werte["luecke"])
	(panel["root"] as Control).tooltip_text = "\n".join(zeilen) if zeilen.size() > 1 else ""


## Boss-Auftritt wie beim Host (Gong, Halle dunkelt ab, Spot auf dem Boss),
## einmal je Kampf und für den ersten Boss-Körper (Zwillinge sind zwei). Große
## Bosse zeigen dazu ihr Banner; so lange wartet das eigene Befehlsmenü.
func _boss_stimmung() -> void:
	if _boss_gezeigt:
		return
	for id in _units:
		var unit: Dictionary = _units[id]
		if not bool(unit.get("boss", false)) or not bool(unit.get("alive", true)) or not _buehne.hat(id):
			continue
		_boss_gezeigt = true
		var boss_id := _boss_id(unit)
		if boss_id != &"":
			_auftritt_laeuft = not Blende.sofort  # Tests und headless warten nicht
			_auftritt_banner = KampfUi.grosser_auftritt(self, boss_id, _buehne, _auftritt_laeuft)
			if _auftritt_laeuft:
				_auftritt_abwarten(_auftritt_banner)
		for i in 3:
			await get_tree().process_frame
		if is_inside_tree() and _buehne.hat(id):
			_buehne.boss_intro(id)
			Sfx.play(&"boss_auftritt")
		return


func _auftritt_abwarten(banner: Control) -> void:
	await KampfUi.auftritt_abwarten(banner)
	# Inzwischen kann der nächste Kampf mit eigenem Auftritt laufen.
	if is_inside_tree() and is_same(banner, _auftritt_banner):
		_auftritt_beenden()


## Auftritt vorbei: Banner weg, das Befehlsmenü öffnet, wenn der Host schon
## gefragt hat.
func _auftritt_beenden() -> void:
	if not _auftritt_laeuft:
		return
	_auftritt_laeuft = false
	KampfUi.boss_banner_ende(_auftritt_banner, _buehne)
	_auftritt_banner = null
	_bestaetigen_gesperrt_bis = Time.get_ticks_msec() + BESTAETIGEN_SPERRE_MS
	if _menue_wartet:
		_menue_wartet = false
		_show_command_menu()


## Kampf-Effekte vom Host (Netz-IDs statt Kämpfern) abspielen.
func _effekte(ereignisse: Array) -> void:
	for e in ereignisse:
		# Krits: Ruck + Hit-Stop spielt KampfEffekte beim Einschlag.
		if String(e.get("art", "")) == "phase":
			KampfUi.phasen_auftritt(self, _buehne, int(e.get("an", -1)), int(e.get("phase", 2)))
		elif String(e.get("art", "")) == "beschwoerung" and _units.has(int(e.get("an", -1))):
			# Ein Gefallener steht wieder auf (Zwilling, Arm). Der Stand dazu kommt
			# erst nach den Effekten, seine Figur braucht der Effekt schon jetzt.
			_units[int(e["an"])]["alive"] = true
	_buehne.effekte.abspielen(ereignisse, _ort_fuer)


func _ort_fuer(id: Variant) -> Variant:
	var schluessel := int(id) if id != null else -1
	if not _panels.has(schluessel):
		return null
	if _buehne.hat(schluessel):
		var mitte: Variant = _buehne.figur_mitte(schluessel)
		return {"welt": mitte, "schluessel": schluessel} if mitte != null else null
	var karte: Control = _panels[schluessel]["root"]
	return {"rect": karte.get_global_rect(), "karte": karte}


## 3D-Figur aus den Netz-Daten des Hosts: Beschwörung, Gegner (mit Rang-
## Schmuck) oder Held (Farbwahl + Ausrüstung).
func _figur_fuer(unit: Dictionary) -> Node3D:
	var figur_id := String(unit.get("figur", ""))
	var arch := String(unit.get("arch", ""))
	var gestalt := StringName(str(unit.get("bfig", "")))
	var figur: Node3D
	var boss := bool(unit.get("boss", false)) and figur_id == ""
	var rang := String(unit.get("rang", ""))
	if figur_id != "":
		figur = FigurenBau.fuer_archetyp(StringName(figur_id))
	elif arch != "" or gestalt != &"":
		# Gestalt eines großen Bosses (Combatant.boss_figur) vor dem Archetyp.
		figur = FigurenBau.gegner_figur(StringName(arch), gestalt, FigurenBau.gegner_optionen(boss, rang,
			String(unit.get("var", "")), int(unit.get("el", Enums.Element.NONE))))
	else:
		var held_name := String(unit.get("name", "?"))
		return FigurenBau.held_mit(FigurenBau.held_farbe_aus(int(unit.get("tile", -1)), held_name),
			unit.get("aus", {}))
	return FigurenBau.schmuecken(figur, rang, bool(unit.get("gulden", false)),
		String(unit.get("sonder", "")), boss)


## Sprite aus den Netz-Daten: Gegner über den Archetyp, Helden übers Porträt.
## Fallbacks: eigener Held » lokales Original, Legacy-Helden » Namens-Tile.
func _unit_sprite(unit: Dictionary, size: int) -> Control:
	var tex: Texture2D = null
	var arch := String(unit.get("arch", ""))
	var unit_name := String(unit.get("name", "?"))
	if _studio != null:
		# Porträt aus der 3D-Figur (Farbe, Ausrüstung, Rang — wie beim Host).
		tex = _studio.textur("%s|%s|%s|%s|%s|%s" % [arch, unit_name, unit.get("tile", -1),
			str(unit.get("aus", {})), unit.get("rang", ""),
			"%s%s%s|%s|%s|%s" % [unit.get("gulden", false), unit.get("sonder", ""), unit.get("boss", false),
				unit.get("var", ""), unit.get("el", Enums.Element.NONE), unit.get("bfig", "")]],
			func() -> Node3D: return _figur_fuer(unit))
	if tex == null and arch != "":
		tex = SpriteLib.enemy(StringName(arch))
	var tile := int(unit.get("tile", -1))
	if tex == null and tile >= 0:
		tex = SpriteLib.tile(tile)
	if tex == null and unit_name == _my_name:
		# Eigener Held ohne Porträt-Tile (älterer Spielstand): das lokale
		# Original kennt sein Sprite noch.
		var hero := Net.my_local_hero()
		if hero != null:
			tex = hero.sprite
	if tex == null:
		tex = SpriteLib.hero(unit_name)  # Legacy-Helden mit festen Namen
	if tex != null:
		var rect := TextureRect.new()
		rect.texture = tex
		rect.custom_minimum_size = Vector2(size, size)
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		return rect
	var fallback := ColorRect.new()
	fallback.custom_minimum_size = Vector2(size, size)
	fallback.color = Color.from_hsv(
		float(absi(hash(String(unit.get("name", "?")))) % 360) / 360.0, 0.55, 0.85)
	return fallback
