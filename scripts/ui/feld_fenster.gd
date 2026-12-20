extends RefCounted
## Feldfenster im Dungeon (Taste [Q]): HP, MP und Leiden aller eigenen Helden,
## darunter die Tränke aus allen Inventaren und die Feldzauber — ohne ins
## Inventar zu wechseln. Oben wählt man das Ziel. Ein Trank kommt zuerst aus dem
## Inventar des Ziels, sonst vom ersten Helden, der ihn trägt.
## Bedienung WASD + E (Fokus eingesperrt), Esc oder dieselbe Taste schließt
## (DungeonScene). Für Co-op-Gäste gibt es das Fenster nicht.

## Kennung eines Knopfs: Nach dem Neuaufbau bekommt derselbe wieder den Fokus.
const KNOPF := &"feld_knopf"
const BREITE := 720
## Höhe der Liste: so viel das Bild hergibt (die Reihen darüber und der Knopf
## darunter brauchen etwa 330), nie mehr als LISTEN_MAX — das ganze Fenster
## bleibt auch bei großer Oberfläche im Bild.
const LISTEN_MAX := 340
const LISTEN_MIN := 160
const UEBRIGES := 330.0


## Öffnet das Fenster; `fertig` wird beim Schließen gerufen.
static func oeffnen(parent: Node, fertig: Callable) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 88
	parent.add_child(layer)
	var studio := PortraitStudio.new()
	layer.add_child(studio)
	layer.set_meta(&"studio", studio)
	# Merksatz: Anker VOR dem Einhängen setzen.
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.KERBE, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.theme = UiTheme.get_theme()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.FENSTER_ABSTAND)
	panel.add_child(box)
	layer.set_meta(&"box", box)
	layer.set_meta(&"fertig", fertig)
	layer.set_meta(&"ziel", vorwahl(GameState.eigene_helden()))
	layer.set_meta(&"ergebnis", "")
	_fuellen(layer, "")
	layer.set_meta(&"freigeben", UiTheme.fokus_einsperren(center))
	Bewegung.ebene_auf(layer)
	Sfx.play(&"menue")
	return layer


static func ist_offen(layer: CanvasLayer) -> bool:
	return layer != null and is_instance_valid(layer) and not layer.is_queued_for_deletion()


static func schliessen(layer: CanvasLayer) -> void:
	if not ist_offen(layer):
		return
	var freigeben: Variant = layer.get_meta(&"freigeben", null)
	if freigeben is Callable and (freigeben as Callable).is_valid():
		(freigeben as Callable).call()
	layer.remove_meta(&"freigeben")
	var fertig: Callable = layer.get_meta(&"fertig")
	Bewegung.zu(layer)
	if fertig.is_valid():
		fertig.call()


## Vorgewähltes Ziel: der erste Gefallene, sonst wem am meisten HP fehlen, bei
## vollen HP wem am meisten MP fehlen.
static func vorwahl(helden: Array[Combatant]) -> Combatant:
	var ziel: Combatant = null
	var kleinster := INF
	for held in helden:
		var wert := -1.0
		if held.is_alive():
			wert = float(held.hp) / maxi(1, held.max_hp)
			if held.hp >= held.max_hp:
				wert = 1.0 + float(held.mp) / maxi(1, held.max_mp)
		if wert < kleinster:
			kleinster = wert
			ziel = held
	return ziel


## Baut den Inhalt neu; `fokus` = Kennung des Knopfs, der den Fokus bekommt.
## Leer (Fenster öffnet): die erste nutzbare Aktion. Ist der gewünschte Knopf
## nicht mehr bedienbar (Held voll, letzter Trank, zu wenig MP, gerade
## gewählter Held), fällt der Fokus nie auf eine Aktion, die etwas verbraucht:
## ein anderer Held, sonst „Schließen“ — der nächste E-Druck kostet nichts.
static func _fuellen(layer: CanvasLayer, fokus: String) -> void:
	var box: VBoxContainer = layer.get_meta(&"box")
	# Ausblenden statt aushängen: der gedrückte Knopf sendet gerade noch.
	for kind in box.get_children():
		kind.hide()
		kind.queue_free()
	box.add_child(Bildschirm.fenster_titel(Loc.pick("Tränke & Feldzauber", "Potions & field spells"), true))
	var helden := GameState.eigene_helden()
	var ziel: Combatant = layer.get_meta(&"ziel")

	var reihe := HBoxContainer.new()
	reihe.add_theme_constant_override("separation", 10)
	reihe.custom_minimum_size.x = BREITE
	box.add_child(reihe)
	for i in helden.size():
		var held := helden[i]
		var spalte := VBoxContainer.new()
		spalte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spalte.add_theme_constant_override("separation", 3)
		reihe.add_child(spalte)
		var knopf := Button.new()
		knopf.text = held.display_name if held.is_alive() \
			else "%s (%s)" % [held.display_name, PartyZustand.gefallen_text()]
		knopf.custom_minimum_size = Vector2(0, 34)
		knopf.clip_text = true
		knopf.tooltip_text = PartyZustand.zeile(held)
		knopf.set_meta(KNOPF, "held:%d" % i)
		UiTheme.als_aktiv(knopf, held == ziel)
		knopf.pressed.connect(func() -> void:
			layer.set_meta(&"ziel", held)
			layer.set_meta(&"ergebnis", "")
			Sfx.play(&"menue")
			_fuellen(layer, "held:%d" % i))
		spalte.add_child(knopf)
		var hp := PartyZustand.hp_balken()
		var mp := PartyZustand.mp_balken()
		PartyZustand.balken_spiegeln(hp, mp, held)
		spalte.add_child(hp)
		spalte.add_child(mp)
		var marken := PartyZustand.marken()
		spalte.add_child(marken)
		PartyZustand.marken_setzen(marken, held)

	var ergebnis := String(layer.get_meta(&"ergebnis"))
	var stand := Label.new()
	stand.text = ergebnis if not ergebnis.is_empty() else Loc.pick("Ziel: %s", "Target: %s") % ziel.display_name
	stand.add_theme_color_override("font_color", UiTheme.TEXT_DIM if ergebnis.is_empty() else UiTheme.BELOHNUNG)
	stand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stand.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stand.custom_minimum_size.x = BREITE
	box.add_child(stand)

	var teile := Bildschirm.scroll_liste(4)
	var scroll: ScrollContainer = teile[0]
	var liste: VBoxContainer = teile[1]
	scroll.size_flags_vertical = Control.SIZE_FILL
	scroll.custom_minimum_size = Vector2(BREITE, clampf(
		layer.get_viewport().get_visible_rect().size.y - UEBRIGES, LISTEN_MIN, LISTEN_MAX))
	box.add_child(scroll)
	_traenke_bauen(layer, liste, helden, ziel)
	_zauber_bauen(layer, liste, helden, ziel)

	var zu := Button.new()
	zu.text = Loc.pick("Schließen (Esc / %s)", "Close (Esc / %s)") % Settings.key_name(&"open_feld")
	zu.custom_minimum_size = Vector2(BREITE, 38)
	zu.set_meta(KNOPF, "zu")
	zu.pressed.connect(func() -> void: schliessen(layer))
	box.add_child(zu)

	# Gesperrte Knöpfe (auch der gewählte Ziel-Held) nehmen keinen Fokus.
	var koepfe := _bedienbar(reihe)
	var aktionen := _bedienbar(liste)
	_nachbarn(koepfe, aktionen, zu)
	var vorfokus: Button = null
	for knopf: Button in koepfe + aktionen:
		if not fokus.is_empty() and String(knopf.get_meta(KNOPF, "")) == fokus:
			vorfokus = knopf
	if vorfokus == null:
		if fokus.is_empty():
			var start: Array[Button] = aktionen + koepfe
			vorfokus = start[0] if not start.is_empty() else zu
		else:
			vorfokus = _nahe_held(koepfe, fokus.get_slice(":", 1).to_int() if fokus.begins_with("held:")
				else helden.find(ziel)) if not koepfe.is_empty() else zu
	vorfokus.grab_focus.call_deferred()
	RaststaetteFenster._ins_bild(vorfokus)


## Der bedienbare Heldenknopf, dessen Platz in der Zeile `nr` am nächsten liegt
## (bei Gleichstand der rechte).
static func _nahe_held(koepfe: Array[Button], nr: int) -> Button:
	var bester: Button = koepfe[0]
	var abstand := 1000
	for knopf in koepfe:
		var platz := String(knopf.get_meta(KNOPF, "")).get_slice(":", 1).to_int()
		if absi(platz - nr) < abstand or (absi(platz - nr) == abstand and platz > nr):
			abstand = absi(platz - nr)
			bester = knopf
	return bester


static func _bedienbar(wurzel: Node) -> Array[Button]:
	var knoepfe: Array[Button] = []
	for knoten in wurzel.find_children("*", "Button", true, false):
		if not (knoten as Button).disabled:
			knoepfe.append(knoten as Button)
	return knoepfe


## Feste Fokus-Wege: A/D bleibt in der Heldenzeile (geometrisch spränge es in
## die breiten Zeilen darunter), in den Zeilen bewirkt es nichts.
static func _nachbarn(koepfe: Array[Button], aktionen: Array[Button], zu: Button) -> void:
	var darunter: Button = aktionen[0] if not aktionen.is_empty() else zu
	for i in koepfe.size():
		var knopf := koepfe[i]
		knopf.focus_neighbor_left = knopf.get_path_to(koepfe[maxi(i - 1, 0)])
		knopf.focus_neighbor_right = knopf.get_path_to(koepfe[mini(i + 1, koepfe.size() - 1)])
		knopf.focus_neighbor_bottom = knopf.get_path_to(darunter)
	if not koepfe.is_empty():
		darunter.focus_neighbor_top = darunter.get_path_to(koepfe[0])
	for knopf: Button in aktionen + ([zu] as Array[Button]):
		knopf.focus_neighbor_left = NodePath(".")
		knopf.focus_neighbor_right = NodePath(".")


## Eine Zeile je Trank-Art aus allen Inventaren, mit den Trägern.
static func _traenke_bauen(layer: CanvasLayer, liste: VBoxContainer, helden: Array[Combatant],
		ziel: Combatant) -> void:
	liste.add_child(Bildschirm.ueberschrift(Loc.pick("Tränke", "Potions")))
	var studio: PortraitStudio = layer.get_meta(&"studio")
	var arten: Array[StringName] = []
	for held in helden:
		for id in held.items:
			if id not in arten:
				arten.append(id)
	if arten.is_empty():
		liste.add_child(_leer(Loc.pick("Keine Tränke in den Inventaren.", "No potions in the inventories.")))
		return
	for id in arten:
		var def := ConsumableLibrary.get_def(id)
		if def == null:
			continue
		var traeger: Array[String] = []
		for held in helden:
			if held.item_anzahl(id) > 0:
				traeger.append("%s %d×" % [held.display_name, held.item_anzahl(id)])
		var knopf := _aktion_knopf("%s  (%s)" % [def.display_name, ", ".join(traeger)], def.description,
			"" if def.wirkt_auf(ziel) else FeldZauber.ohne_wirkung(ziel.display_name))
		knopf.icon = VorratIcons.trank(studio, id)
		knopf.texture_filter = UiHolz.ICON_FILTER_KNOPF
		knopf.add_theme_constant_override("icon_max_width", 26)
		knopf.set_meta(KNOPF, "trank:%s" % id)
		knopf.pressed.connect(func() -> void: _trinken(layer, id))
		liste.add_child(knopf)


static func _zauber_bauen(layer: CanvasLayer, liste: VBoxContainer, helden: Array[Combatant],
		ziel: Combatant) -> void:
	liste.add_child(Bildschirm.ueberschrift(Loc.pick("Feldzauber", "Field spells")))
	var angebote := FeldZauber.angebote(helden)
	if angebote.is_empty():
		liste.add_child(_leer(Loc.pick("Keine Feldzauber.", "No field spells.")))
		return
	for angebot: Array in angebote:
		var caster: Combatant = angebot[0]
		var skill: Skill = angebot[1]
		var ziele := FeldZauber.ziele(skill, caster, ziel, helden)
		var knopf := _aktion_knopf("%s: %s (%s)" % [caster.display_name, skill.display_name,
			FeldZauber.kosten_text(skill, caster, ziele)],
			"%d/%d MP" % [caster.mp, caster.max_mp],
			FeldZauber.sperrgrund(skill, caster, ziele, ziel))
		var kennung := "zauber:%d:%d" % [helden.find(caster), caster.skills.find(skill)]
		knopf.set_meta(KNOPF, kennung)
		knopf.pressed.connect(func() -> void: _wirken(layer, caster, skill, kennung))
		liste.add_child(knopf)


## Zeile der Liste: oben der Name, darunter die Wirkung — bei einem gesperrten
## Knopf stattdessen sein Grund (er ist per Tastatur nicht erreichbar, ein
## Tooltip wäre nie zu sehen).
static func _aktion_knopf(titel: String, zusatz: String, sperrgrund: String) -> Button:
	var knopf := Button.new()
	knopf.text = "%s\n%s" % [titel, zusatz if sperrgrund.is_empty() else sperrgrund]
	knopf.disabled = not sperrgrund.is_empty()
	knopf.alignment = HORIZONTAL_ALIGNMENT_LEFT
	knopf.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	knopf.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_UNTER)
	knopf.custom_minimum_size = Vector2(0, 40)
	return knopf


static func _leer(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	return label


static func _trinken(layer: CanvasLayer, id: StringName) -> void:
	var ziel: Combatant = layer.get_meta(&"ziel")
	var von: Combatant = ziel if ziel.item_anzahl(id) > 0 else null
	for held in GameState.eigene_helden():
		if von == null and held.item_anzahl(id) > 0:
			von = held
	var def := ConsumableLibrary.get_def(id)
	if von == null or def == null or not def.wirkt_auf(ziel):
		Sfx.play(&"fehler")
		return
	var wirkung := def.im_feld_anwenden(ziel)
	von.item_nehmen(id)
	GameState.save_game()
	Sfx.play(&"trank")
	layer.set_meta(&"ergebnis", "%s: %s %s" % [def.display_name, ziel.display_name, wirkung])
	_fuellen(layer, "trank:%s" % id)


static func _wirken(layer: CanvasLayer, caster: Combatant, skill: Skill, kennung: String) -> void:
	var ziel: Combatant = layer.get_meta(&"ziel")
	var ergebnis := FeldZauber.wirken(skill, caster,
		FeldZauber.ziele(skill, caster, ziel, GameState.eigene_helden()))
	if ergebnis.is_empty():
		Sfx.play(&"fehler")
		return
	GameState.save_game()
	Sfx.play(&"heilung")
	layer.set_meta(&"ergebnis", ergebnis)
	_fuellen(layer, kennung)
