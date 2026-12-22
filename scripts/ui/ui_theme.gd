class_name UiTheme
extends RefCounted
## Zentrales UI-Theme (STIL-3D.md 7e): Tafeln und Knöpfe aus dunklem Holz
## mit Messing (UiHolz: prozedurale ImageTexture + StyleBoxTexture, 9-Slice,
## kein Shader), Tooltips aus Pergament, Gold für Hover/aktiv, eine eigene
## kühle Fokus-Rolle für WASD+E. Alle Farben kommen aus Stil3D.PAL — die
## einzige Farbquelle; Seltenheit bleibt LootGenerator.RARITY_COLORS.
## Jede Szene setzt `theme = UiTheme.get_theme()` auf ihrem Root und holt
## sich mit `make_background(ort)` die 3D-Kulisse (MenueKulisse).

const GOLD: Color = Stil3D.PAL["gold"]            ## Hover, aktiv, Titel, Info
const MESSING: Color = Stil3D.PAL["messing"]      ## Rahmen, Linien
const FOKUS: Color = Stil3D.PAL["fokus"]          ## NUR der Tastatur-Fokus
const ACCENT: Color = Stil3D.PAL["warnrot"]       ## Warnung, Gefahr, Hinterhalt
const TEXT: Color = Stil3D.PAL["ui_text"]
const TEXT_HELL: Color = Stil3D.PAL["ui_text_hell"]
const TEXT_DIM := Color(Stil3D.PAL["ui_text"], 0.55)  ## ui_text, halb deckend
const TINTE: Color = Stil3D.PAL["tinte"]          ## Text auf Pergament
const HOLZ_TIEF: Color = Stil3D.PAL["ui_holz_tief"]
const KERBE: Color = Stil3D.PAL["ui_kerbe"]
const HP_FILL: Color = Stil3D.PAL["hp_gut"]
const BAR_BG: Color = Stil3D.PAL["ui_kerbe"]
## Textrollen (Rest Paket 5): jede Szene färbt über diese Namen, nie mit
## eigenen Werten. Seltenheit bleibt LootGenerator.RARITY_COLORS.
const GUT: Color = Stil3D.PAL["ui_gut"]
const SCHLECHT: Color = Stil3D.PAL["ui_schlecht"]
const INFO: Color = Stil3D.PAL["ui_info"]
const WERKSTOFF: Color = Stil3D.PAL["ui_werkstoff"]
const BELOHNUNG: Color = Stil3D.PAL["ui_belohnung"]
const ACHTUNG: Color = Stil3D.PAL["ui_achtung"]
## Deckkraft-Stufen als modulate (weiß = Eigenfarbe bleibt): Nebentext,
## leicht gedämpft, inaktiv/tot. Nebentext nie unter 0.6 — darunter fiel
## der Kontrast auf dem dunklen Holz unter 4,5:1.
const BLASS := Color(1, 1, 1, 0.6)
const HALB := Color(1, 1, 1, 0.75)
const INAKTIV := Color(1, 1, 1, 0.4)
## Tastenkappen im HUD (Knopf-Look ohne Knopf).
const BUTTON: Color = Stil3D.PAL["ui_holz"]
const BUTTON_KANTE: Color = Stil3D.PAL["messing_dunkel"]
## Schriftstufen: wenige klare Größen statt vieler Einzelwerte. Fenstertitel
## (Kopfzone eines Fensters; klein = Hinweis- und Meldungsfenster),
## Bildschirmtitel, Überschrift (Spalten, Abschnitte), Menü (große Knöpfe in
## Hauptmenü und Fenstern), Text (Standard des Themes), Untertitel (Erklärzeile
## unter dem Bildschirmtitel, Zeilen in Meldungsfenstern), Nebentext (Hinweise
## — die kleinste Stufe für ganze Sätze) und Marke (Kurzangaben in festen
## Kacheln: Item-Level, Sockel).
const SCHRIFT_FENSTER := 32
const SCHRIFT_FENSTER_KLEIN := 22
const SCHRIFT_TITEL := 28
const SCHRIFT_KOPF := 18
const SCHRIFT_MENUE := 16
const SCHRIFT_TEXT := 14
const SCHRIFT_UNTER := 13
const SCHRIFT_NEBEN := 12
const SCHRIFT_MARKE := UiHolz.MARKE_SCHRIFT
## Zeilenabstand in Fenstern (Titel, Zeilen, Knöpfe untereinander).
const FENSTER_ABSTAND := 12

static var _theme: Theme = null
static var _innen: Theme = null


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	# Alle Holz-Texturen auf einmal und parallel malen (statt nacheinander
	# beim ersten box()-Aufruf je Art).
	UiHolz.vorbereiten()
	_tooltip_haken_setzen()
	var theme := Theme.new()
	theme.default_font_size = SCHRIFT_TEXT

	# Knöpfe = Holzklötze mit Messing-Unterkante; Hover = etwas helleres Holz
	# mit Messingsaum, Drücken sinkt ein (Kante weg, Inhalt rutscht), gesperrt =
	# flach und ergraut, Fokus = der kühle Leuchtrahmen über allem. Gewählt
	# (als_aktiv) = dunkles Holz mit Goldrahmen und Goldschein.
	for typ in ["Button", "OptionButton", "MenuButton"]:
		theme.set_stylebox("normal", typ, UiHolz.box("knopf"))
		theme.set_stylebox("hover", typ, UiHolz.box("knopf_hover"))
		theme.set_stylebox("pressed", typ, UiHolz.box("knopf_druck"))
		theme.set_stylebox("hover_pressed", typ, UiHolz.box("knopf_druck"))
		theme.set_stylebox("disabled", typ, UiHolz.box("knopf_aus"))
		theme.set_stylebox("focus", typ, UiHolz.fokus_box())
		theme.set_color("font_color", typ, TEXT)
		theme.set_color("font_hover_color", typ, TEXT_HELL)
		theme.set_color("font_pressed_color", typ, GOLD)
		theme.set_color("font_hover_pressed_color", typ, GOLD)
		theme.set_color("font_focus_color", typ, TEXT_HELL)
		theme.set_color("font_disabled_color", typ, TEXT_DIM)
		theme.set_color("font_outline_color", typ, KERBE)
		theme.set_constant("outline_size", typ, 3)
	# Schalter (Optionen): ohne Klotz, nur Hover-Fach und Fokus.
	var leer := StyleBoxEmpty.new()
	leer.set_content_margin_all(4)
	for zustand in ["normal", "pressed", "disabled", "hover_pressed"]:
		theme.set_stylebox(zustand, "CheckButton", leer)
	theme.set_stylebox("hover", "CheckButton", UiHolz.box("fach"))
	theme.set_stylebox("focus", "CheckButton", UiHolz.fokus_box())
	# Eigene Schalter-Icons: Godots dunkle Standard-Schiene ging auf dem Holz
	# unter („Aus“ las sich wie bloßer Text).
	theme.set_icon("checked", "CheckButton", UiHolz.schalter(true))
	theme.set_icon("unchecked", "CheckButton", UiHolz.schalter(false))
	theme.set_icon("checked_disabled", "CheckButton", UiHolz.schalter(true, true))
	theme.set_icon("unchecked_disabled", "CheckButton", UiHolz.schalter(false, true))
	theme.set_icon("checked_mirrored", "CheckButton", UiHolz.schalter(true))
	theme.set_icon("unchecked_mirrored", "CheckButton", UiHolz.schalter(false))
	theme.set_icon("checked_disabled_mirrored", "CheckButton", UiHolz.schalter(true, true))
	theme.set_icon("unchecked_disabled_mirrored", "CheckButton", UiHolz.schalter(false, true))
	theme.set_color("font_color", "CheckButton", TEXT)
	theme.set_color("font_hover_color", "CheckButton", TEXT_HELL)
	theme.set_color("font_pressed_color", "CheckButton", TEXT)
	theme.set_color("font_hover_pressed_color", "CheckButton", TEXT_HELL)
	theme.set_color("font_focus_color", "CheckButton", TEXT_HELL)

	theme.set_stylebox("panel", "PopupMenu", UiHolz.box("tafel"))
	theme.set_stylebox("hover", "PopupMenu", UiHolz.box("knopf_hover"))
	theme.set_color("font_color", "PopupMenu", TEXT)
	theme.set_color("font_hover_color", "PopupMenu", TEXT_HELL)
	theme.set_color("font_separator_color", "PopupMenu", MESSING)

	# Tafeln: ruhiger dunkler Grund im Messingrahmen mit Nieten. Innerhalb einer
	# Inhaltstafel (Bildschirm.tafel) werden Zeilen zu eingelassenen Fächern
	# (innen_theme) — sonst stapelten sich Messingrahmen.
	theme.set_stylebox("panel", "PanelContainer", UiHolz.box("tafel"))

	# Labels: Schlagschatten in Kerbenfarbe, Text über 3D bleibt lesbar.
	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_shadow_color", "Label", Color(KERBE, 0.75))
	theme.set_constant("shadow_offset_x", "Label", 1)
	theme.set_constant("shadow_offset_y", "Label", 2)
	# Eingabefelder: eingelassene dunkle Kerbe.
	for typ in ["LineEdit", "TextEdit"]:
		theme.set_stylebox("normal", typ, UiHolz.box("feld"))
		theme.set_stylebox("read_only", typ, UiHolz.box("feld"))
		theme.set_stylebox("focus", typ, UiHolz.fokus_box())
		theme.set_color("font_color", typ, TEXT)
		theme.set_color("caret_color", typ, GOLD)
		theme.set_color("font_placeholder_color", typ, TEXT_DIM)
		theme.set_color("selection_color", typ, Color(GOLD, 0.35))

	# Slider (Lautstärke): Kerbe als Leiste, Messing gefüllt, Gold beim Greifen.
	var slider_bg := _box(BAR_BG, true, Color(MESSING, 0.5))
	slider_bg.content_margin_top = 3
	slider_bg.content_margin_bottom = 3
	theme.set_stylebox("slider", "HSlider", slider_bg)
	theme.set_stylebox("grabber_area", "HSlider", _box(MESSING))
	theme.set_stylebox("grabber_area_highlight", "HSlider", _box(GOLD))
	theme.set_stylebox("focus", "HSlider", UiHolz.fokus_box())

	# Fortschrittsbalken (HP/MP)
	theme.set_stylebox("background", "ProgressBar", _box(BAR_BG))
	theme.set_stylebox("fill", "ProgressBar", _box(HP_FILL))

	# Log-/Textflächen
	theme.set_stylebox("normal", "RichTextLabel", UiHolz.box("feld"))
	theme.set_color("default_color", "RichTextLabel", TEXT)

	# Tooltips: Pergament mit Tinte.
	theme.set_stylebox("panel", "TooltipPanel", UiHolz.box("pergament"))
	theme.set_color("font_color", "TooltipLabel", TINTE)
	theme.set_color("font_shadow_color", "TooltipLabel", Color(0, 0, 0, 0))

	# Trennlinien als Messingfaden, der an den Enden ausläuft.
	theme.set_stylebox("separator", "HSeparator", UiHolz.linie())
	theme.set_constant("separation", "HSeparator", 8)
	theme.set_stylebox("separator", "VSeparator", UiHolz.linie(true))

	# Scrollbereiche unauffällig; Scrollbalken schlank: dunkle Rille, Griff in
	# gedämpftem Messing, unter der Maus heller, gegriffen Gold.
	theme.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	theme.set_stylebox("grabber", "VScrollBar", _balken(MESSING.lerp(BUTTON_KANTE, 0.45)))
	theme.set_stylebox("grabber_highlight", "VScrollBar", _balken(MESSING))
	theme.set_stylebox("grabber_pressed", "VScrollBar", _balken(GOLD))
	theme.set_stylebox("scroll", "VScrollBar", _balken(Color(KERBE, 0.75)))

	_theme = theme
	return _theme


## Pergament-Tooltips umbrechen (Rest Paket 5): Godots Standard-Tooltip
## bricht nie um — lange Erklärungen (Werkstatt, Optionen)
## liefen als EINE Zeile quer über den Bildschirm. Ein Haken auf
## SceneTree.node_added bricht den Text des Tooltip-Labels um, bevor Godot
## die Größe des Pergaments misst (das Label kommt mit Text in den Baum).
const TOOLTIP_BREITE := 420.0
static var _tooltip_haken := false


static func _tooltip_haken_setzen() -> void:
	if _tooltip_haken:
		return
	var baum := Engine.get_main_loop() as SceneTree
	if baum == null:
		return
	baum.node_added.connect(_tooltip_umbrechen)
	baum.node_added.connect(_knopf_anmelden)
	baum.root.gui_focus_changed.connect(_fokus_gewechselt)
	_tooltip_haken = true


## Gesperrte Knöpfe sind per Tastatur nicht erreichbar (Feinschliff
## 2026-11-02): Godot fokussiert auch disabled-Knöpfe — WASD landete z. B.
## auf „Gewöhnliche verkaufen (0 Teile)“. Jeder Knopf prüft beim Einhängen
## und bei jedem Neuzeichnen (disabled ändern zeichnet neu), ob er gesperrt
## ist, und nimmt sich dann aus der Fokus-Kette; entsperrt kehrt der alte
## Fokus-Modus zurück. Meta &"fokus_trotz_gesperrt" schaltet das ab.
const _FOKUS_VORHER := &"_fokus_vorher"
const FOKUS_EINGESPERRT := &"_fokus_eingesperrt"


static func _knopf_anmelden(knoten: Node) -> void:
	if not knoten is BaseButton:
		return
	var knopf := knoten as BaseButton
	if not knopf.has_meta(&"_fokus_haken"):
		knopf.set_meta(&"_fokus_haken", true)
		# Verzögert über eine schwache Referenz: ein inzwischen freigegebener
		# Knopf darf den aufgeschobenen Aufruf nicht scheitern lassen.
		var ref: WeakRef = weakref(knopf)
		var spaeter := func() -> void: _gesperrt_pruefen_ref.call_deferred(ref)
		knopf.draw.connect(spaeter)
		knopf.focus_exited.connect(spaeter)
	_gesperrt_pruefen(knopf)


static func _gesperrt_pruefen_ref(ref: WeakRef) -> void:
	var knopf: Object = ref.get_ref()
	if knopf is BaseButton:
		_gesperrt_pruefen(knopf as BaseButton)


static func _gesperrt_pruefen(knopf: BaseButton) -> void:
	if not is_instance_valid(knopf) or knopf.has_meta(&"fokus_trotz_gesperrt"):
		return
	if knopf.disabled:
		if knopf.focus_mode == Control.FOCUS_NONE:
			return
		if knopf.has_focus():
			# Fokus erst weitergeben — ohne Ziel bleibt er hier (sonst wäre
			# die Tastatur tot); beim Verlassen wird erneut geprüft.
			var weiter := knopf.find_next_valid_focus()
			if weiter == null or weiter == knopf:
				return
			weiter.grab_focus()
		knopf.set_meta(_FOKUS_VORHER, knopf.focus_mode)
		knopf.focus_mode = Control.FOCUS_NONE
	elif knopf.has_meta(_FOKUS_VORHER) and not knopf.has_meta(FOKUS_EINGESPERRT):
		knopf.focus_mode = int(knopf.get_meta(_FOKUS_VORHER))
		knopf.remove_meta(_FOKUS_VORHER)


static func _tooltip_umbrechen(knoten: Node) -> void:
	if not knoten is Label:
		return
	var label := knoten as Label
	if label.theme_type_variation != &"TooltipLabel" or label.text.is_empty():
		return
	label.text = umbrechen(label.text, label.get_theme_font(&"font"),
		label.get_theme_font_size(&"font_size"), TOOLTIP_BREITE)


## Fokus-Tafel: der Tooltip auch bei Tastaturfokus. Wer mit WASD + E spielt,
## fährt nie mit der Maus über ein Element — Skill-Details, Trankbeschreibung
## und Gegner-Infos blieben unsichtbar. Bekommt ein Element mit tooltip_text
## den Fokus und war die letzte Eingabe eine Taste, erscheint nach kurzer
## Verzögerung dasselbe Pergament daneben. Es verschwindet, wenn der Fokus
## weiterwandert, das Element verschwindet (Neuaufbau, Szenenwechsel) oder
## die Maus bedient wird. Die Tafel ist kein Fenster: eigene Ebene über
## allem, ohne Knopf, fängt weder Maus noch Fokus. Gearbeitet wird nur beim
## Fokuswechsel (Viewport.gui_focus_changed), nie je Bild.
## Meta der Tafel-Ebene: Die KI-Brücke liest Tooltips selbst und lässt sie aus.
const FOKUS_TAFEL := &"fokus_tafel"
const FOKUS_TAFEL_VERZUG := 0.3
## Über Hinweisen (85), Händler-Fenster (88) und Koop-Anfragen (90).
const FOKUS_TAFEL_EBENE := 95
const _TAFEL_PLATZ := &"fokus_tafel_platz"
const _TAFEL_ABSTAND := 10.0
const _TAFEL_RAND := 8.0
static var _tastatur := false
static var _tafel: CanvasLayer = null
static var _tafel_anker: Control = null
static var _tafel_lauf := 0


## Vom Autoload Fokus für jede Eingabe gerufen: merkt, ob zuletzt eine Taste
## (Tastatur, Gamepad) oder die Maus bedient wurde. Klick, Mausrad und echte
## Mausbewegung räumen die Tafel weg — ab da gilt wieder der Maus-Tooltip
## (auch für alle, die nur Inventar oder Esc per Taste drücken und sonst mit
## der Maus spielen).
static func eingabe_merken(event: InputEvent) -> void:
	var maus := false
	if event is InputEventMouseButton:
		maus = event.is_pressed()
	elif event is InputEventMouseMotion:
		# Ohne Weg zählt die Meldung nicht (das Fenster schickt sie auch im Stand).
		maus = (event as InputEventMouseMotion).relative != Vector2.ZERO
	elif event is InputEventKey or event is InputEventJoypadButton:
		if event.is_pressed():
			_tastatur = true
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) >= 0.5:
		_tastatur = true
	if maus and _tastatur:
		_tastatur = false
		fokus_tafel_weg()


## Wunschplatz der Fokus-Tafel für alle Elemente unter `bereich`: zuerst an
## der Seite `seite` (sonst rechts, links, darunter, darüber). Die Elemente
## in `frei` bleiben unverdeckt, solange irgendein Platz das erlaubt.
static func fokus_tafel_platz(bereich: Control, seite: Side, frei: Array[Control] = []) -> void:
	bereich.set_meta(_TAFEL_PLATZ, {"seite": seite, "frei": frei})


static func _fokus_gewechselt(element: Control) -> void:
	fokus_tafel_weg()
	if not _tastatur or element == null or not element.is_inside_tree():
		return
	# Verzögert und über eine schwache Referenz: Wer den Fokus nur durchreicht,
	# löst nichts aus; tooltip_text wird erst beim Zeigen gelesen (viele
	# Stellen setzen ihn nach dem Einhängen oder nach dem Fokus). Echte Zeit,
	# damit das Kampftempo die Tafel nicht verzögert.
	var lauf := _tafel_lauf
	var ref: WeakRef = weakref(element)
	element.get_tree().create_timer(FOKUS_TAFEL_VERZUG, true, false, true).timeout.connect(
		func() -> void: _fokus_tafel_zeigen(ref, lauf))


## Tafel wegräumen (auch eine, die noch auf ihre Verzögerung wartet).
static func fokus_tafel_weg() -> void:
	_tafel_lauf += 1
	if is_instance_valid(_tafel_anker):
		for sig: Signal in [_tafel_anker.focus_exited, _tafel_anker.tree_exiting]:
			if sig.is_connected(fokus_tafel_weg):
				sig.disconnect(fokus_tafel_weg)
	_tafel_anker = null
	if is_instance_valid(_tafel):
		_tafel.visible = false
		_tafel.queue_free()
	_tafel = null


static func _fokus_tafel_zeigen(ref: WeakRef, lauf: int) -> void:
	var element := ref.get_ref() as Control
	if lauf != _tafel_lauf or element == null or not element.is_inside_tree() or not element.has_focus():
		return
	var text := _tafel_text(element)
	if text.is_empty():
		return
	_tafel = CanvasLayer.new()
	_tafel.layer = FOKUS_TAFEL_EBENE
	_tafel.set_meta(FOKUS_TAFEL, true)
	var tafel := PanelContainer.new()
	tafel.theme = get_theme()
	tafel.add_theme_stylebox_override("panel", get_theme().get_stylebox("panel", "TooltipPanel"))
	tafel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tafel.add_child(tafel)
	var label := Label.new()
	# Tinte auf Pergament; beim Einhängen bricht _tooltip_umbrechen den Text
	# um wie beim Maus-Tooltip.
	label.theme_type_variation = &"TooltipLabel"
	label.text = text
	tafel.add_child(label)
	element.get_tree().root.add_child(_tafel)
	tafel.reset_size()
	var seite := -1
	var frei: Array[Rect2] = []
	var knoten: Node = element
	while knoten != null:
		if knoten.has_meta(_TAFEL_PLATZ):
			var platz: Dictionary = knoten.get_meta(_TAFEL_PLATZ)
			seite = platz["seite"]
			for c in platz["frei"]:
				if is_instance_valid(c) and (c as Control).is_visible_in_tree():
					frei.append(_bild_rechteck(c))
			break
		knoten = knoten.get_parent()
	tafel.position = tafel_stelle(_bild_rechteck(element), tafel.size, element.get_viewport_rect().size, seite, frei)
	_tafel_anker = element
	element.focus_exited.connect(fokus_tafel_weg)
	element.tree_exiting.connect(fokus_tafel_weg)
	Bewegung.auf(tafel, Bewegung.VON_TAFEL)


## Text der Tafel für ein fokussiertes Element ("" = keine Tafel). Wiederholt
## der Tooltip nur die Beschriftung (voller Name an Listenknöpfen), zeigt die
## Tafel ihn nur, wenn der Knopf die Beschriftung wirklich kürzt.
static func _tafel_text(element: Control) -> String:
	var text := element.tooltip_text.strip_edges()
	var knopf := element as Button
	if knopf == null or text != knopf.text.strip_edges():
		return text
	if not knopf.clip_text and knopf.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING:
		return ""
	var breite := knopf.get_theme_font(&"font").get_string_size(knopf.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		knopf.get_theme_font_size(&"font_size")).x
	return text if breite > knopf.size.x - knopf.get_theme_stylebox(&"normal").get_minimum_size().x else ""


## Rechteck eines Elements im Bild (auch auf einer eigenen Ebene).
static func _bild_rechteck(element: Control) -> Rect2:
	var lage := element.get_global_transform_with_canvas()
	return Rect2(lage.origin, element.size * lage.get_scale())


## Stelle der Fokus-Tafel: neben dem Element (rechts, links, darunter,
## darüber — `seite` zuerst), ganz im Bild und nie über dem Element. Flächen
## in `frei` bleiben unverdeckt, solange ein Platz das erlaubt. Passt die
## Tafel nirgends daneben, steht sie ins Bild geklemmt rechts.
static func tafel_stelle(anker: Rect2, groesse: Vector2, bild: Vector2, seite := -1,
		frei: Array[Rect2] = []) -> Vector2:
	var seiten: Array[int] = [SIDE_RIGHT, SIDE_LEFT, SIDE_BOTTOM, SIDE_TOP]
	if seite in seiten:
		seiten.erase(seite)
		seiten.push_front(seite)
	var flaeche := Rect2(Vector2(_TAFEL_RAND, _TAFEL_RAND), bild - 2.0 * Vector2(_TAFEL_RAND, _TAFEL_RAND))
	var notfalls := Vector2.INF
	for s in seiten:
		var stelle := _tafel_versuch(anker, groesse, flaeche, s, frei)
		var feld := Rect2(stelle, groesse)
		if not flaeche.grow(0.5).encloses(feld) or feld.intersects(anker):
			continue
		var verdeckt := false
		for f in frei:
			verdeckt = verdeckt or feld.intersects(f)
		if not verdeckt:
			return stelle
		if notfalls == Vector2.INF:
			notfalls = stelle
	if notfalls != Vector2.INF:
		return notfalls
	return _tafel_versuch(anker, groesse, flaeche, SIDE_RIGHT, []).clamp(flaeche.position,
		(flaeche.end - groesse).max(flaeche.position))


## Eine Seite ausprobieren: Die Tafel liegt an der Kante des Elements, längs
## dazu ins Bild geschoben und — wenn es geht — an den Flächen in `frei` vorbei.
static func _tafel_versuch(anker: Rect2, groesse: Vector2, flaeche: Rect2, seite: int,
		frei: Array[Rect2]) -> Vector2:
	var stelle := Vector2(anker.end.x + _TAFEL_ABSTAND, anker.position.y)
	var achse := Vector2.AXIS_Y  # längs verschiebbar: neben dem Element die Höhe
	match seite:
		SIDE_LEFT:
			stelle.x = anker.position.x - _TAFEL_ABSTAND - groesse.x
		SIDE_BOTTOM:
			stelle = Vector2(anker.get_center().x - groesse.x * 0.5, anker.end.y + _TAFEL_ABSTAND)
			achse = Vector2.AXIS_X
		SIDE_TOP:
			stelle = Vector2(anker.get_center().x - groesse.x * 0.5, anker.position.y - _TAFEL_ABSTAND - groesse.y)
			achse = Vector2.AXIS_X
	var von := flaeche.position[achse]
	var bis := maxf(von, flaeche.end[achse] - groesse[achse])
	stelle[achse] = clampf(stelle[achse], von, bis)
	for f in frei:
		if not Rect2(stelle, groesse).intersects(f):
			continue
		var davor := f.position[achse] - _TAFEL_ABSTAND - groesse[achse]
		var danach := f.end[achse] + _TAFEL_ABSTAND
		var naeher_davor := absf(davor - stelle[achse]) <= absf(danach - stelle[achse])
		if davor >= von and (naeher_davor or danach > bis):
			stelle[achse] = davor
		elif danach <= bis:
			stelle[achse] = danach
	return stelle


## Text an Wortgrenzen so umbrechen, dass keine Zeile breiter als `breite`
## wird (vorhandene Zeilenumbrüche bleiben; ein einzelnes überlanges Wort
## bleibt ganz).
static func umbrechen(text: String, schrift: Font, groesse: int, breite: float) -> String:
	if schrift == null:
		return text
	var zeilen: PackedStringArray = []
	for absatz in text.split("\n"):
		var zeile := ""
		for wort in absatz.split(" "):
			var probe := wort if zeile.is_empty() else zeile + " " + wort
			if not zeile.is_empty() and schrift.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1,
					groesse).x > breite:
				zeilen.append(zeile)
				zeile = wort
			else:
				zeile = probe
		zeilen.append(zeile)
	return "\n".join(zeilen)


## Theme für den Inhalt einer Tafel (Bildschirm.tafel): Zeilen-Panels sind
## dort eingelassene Fächer statt eigener Messingtafeln. Alles andere erbt
## vom Haupt-Theme.
static func innen_theme() -> Theme:
	if _innen != null:
		return _innen
	_innen = Theme.new()
	_innen.set_stylebox("panel", "PanelContainer", UiHolz.box("fach"))
	return _innen


static func _box(color: Color, bordered := false, border_color := MESSING) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(5)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	if bordered:
		box.set_border_width_all(1)
		box.border_color = border_color
	return box


## Scrollbalken-Teil (Rille oder Griff): SCROLL_BREITE breit, ganz rund.
const SCROLL_BREITE := 12


static func _balken(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	var halb := SCROLL_BREITE * 0.5
	box.bg_color = color
	box.set_corner_radius_all(int(halb))
	box.content_margin_left = halb
	box.content_margin_right = halb
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	return box


## Gefahr-Knopf (Löschen): Schrift in Warnrot in jedem Zustand, auch mit
## Tastatur-Fokus — nie mit „Laden“/„Betreten“ zu verwechseln.
static func gefahr(button: Button) -> void:
	button.add_theme_color_override("font_color", ACCENT.lightened(0.25))
	button.add_theme_color_override("font_hover_color", ACCENT.lightened(0.4))
	button.add_theme_color_override("font_focus_color", ACCENT.lightened(0.4))
	button.add_theme_color_override("font_pressed_color", ACCENT.lightened(0.4))
	button.add_theme_color_override("font_hover_pressed_color", ACCENT.lightened(0.4))


## Fokusrahmen für selbstgebaute Kacheln (PanelContainer zeichnen keinen
## eigenen) — derselbe kühle Leuchtrahmen wie bei Knöpfen.
static func fokus_rahmen() -> StyleBoxFlat:
	return UiHolz.fokus_box()


## Rauchglas in Holzton für Text über 3D-Szenen (Kampflog über der Arena,
## Dungeon-HUD): leichter als eine Holztafel, Messingfaden oben und unten.
static func glas_tafel() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(HOLZ_TIEF, 0.8)
	box.border_color = Color(MESSING, 0.5)
	box.border_width_top = 1
	box.border_width_bottom = 1
	box.set_corner_radius_all(6)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box


## 3D-Kulisse für alle Menü-/Hub-Szenen (STIL-3D 7e): die eigene Party im
## Diorama — `ort` wählt das Herzstück (lager, taverne, schmiede, laden),
## `ruhig` dunkelt für textlastige Bildschirme stärker ab, `versatz` rückt das
## Diorama zur Seite (Camera3D.h_offset; Hauptmenü: Knopfspalte links).
static func make_background(ort: StringName = &"lager", ruhig := false, versatz := 0.0) -> Control:
	var bg := MenueKulisse.new(ort, ruhig)
	bg.versatz = versatz
	# WICHTIG: Anker VOR dem Einhängen setzen — nach add_child greift der
	# Preset nicht mehr zuverlässig (Godot-Layout-Eigenheit, Größe blieb 0).
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.z_index = -1
	return bg


## Einmaliger Onboarding-Hinweis: abgedunkeltes Overlay mit Titel, Text
## und OK — der Aufrufer prüft GameState.first_time() selbst.
## Merksatz: Anker VOR dem Einhängen setzen.
## Ebene der Hinweis-Fenster (show_hint) — die Stadt erkennt sie daran.
const HINWEIS_EBENE := 85


static func show_hint(parent: Node, title: String, text: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = HINWEIS_EBENE
	parent.add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(KERBE, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.theme = get_theme()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	Bewegung.ebene_auf(layer)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", FENSTER_ABSTAND)
	panel.add_child(box)
	box.add_child(Bildschirm.fenster_titel(title, true))
	var body := Label.new()
	body.text = text
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(480, 0)
	box.add_child(body)
	var ok := Button.new()
	ok.text = "OK"
	ok.custom_minimum_size = Vector2(160, 40)
	box.add_child(ok)
	var freigeben := fokus_einsperren(center)
	ok.pressed.connect(func() -> void:
		freigeben.call()
		Bewegung.zu(layer))
	ok.grab_focus.call_deferred()


## Tastatur-Fokus im Fenster halten (Spieltest 2026-10-19): solange es offen
## ist, sind alle anderen Elemente nicht per Tastatur erreichbar — sonst
## springt WASD auf (gesperrte) Knöpfe dahinter, z.B. Gegner-Ziele unter dem
## Sieg-Fenster. Gibt die Rücknahme zurück (beim Schließen aufrufen).
## Tastatur-Fokus über einen Neuaufbau retten (Händler, Schmiede, Taverne,
## Spielstände bauen ihre Listen nach jeder Aktion neu): VOR dem Neuaufbau
## aufrufen — die Position des fokussierten Knopfs unter den bedienbaren
## Knöpfen von `wurzel` wird gemerkt und am Ende des Bilds wieder fokussiert
## (gesperrt » der nächste freie). Sonst war der Fokus weg, und der nächste
## Druck auf E traf einen ganz anderen Knopf (Prüfung 2026-11-09).
## Auch der Scrollstand bleibt: Die neuen Knöpfe haben beim Fokussieren noch
## keinen Platz, follow_focus spränge an den Anfang der Liste. Bis das Layout
## steht, folgen die Listen deshalb nicht; danach kommt der fokussierte Knopf
## ins Bild, falls er seinen Platz gewechselt hat.
static func fokus_retten(wurzel: Control) -> void:
	if not wurzel.is_inside_tree():
		return
	var besitzer := wurzel.get_viewport().gui_get_focus_owner()
	if besitzer == null or not wurzel.is_ancestor_of(besitzer):
		return
	var index := _fokus_knoepfe(wurzel).find(besitzer)
	if index < 0:
		return
	(func() -> void: _fokus_setzen(wurzel, index)).call_deferred()
	_rollen_folgen_wieder(wurzel, _rollen_anhalten(wurzel))


## Hält die Scroll-Listen in und um `wurzel` an (follow_focus aus); gibt die
## zurück, die vorher folgten.
static func _rollen_anhalten(wurzel: Control) -> Array:
	var knoten: Array = wurzel.find_children("*", "ScrollContainer", true, false)
	var ahn: Node = wurzel
	while ahn != null:
		knoten.append(ahn)
		ahn = ahn.get_parent()
	var rollen := []
	for k in knoten:
		if k is ScrollContainer and (k as ScrollContainer).follow_focus:
			(k as ScrollContainer).follow_focus = false
			rollen.append(k)
	return rollen


static func _rollen_folgen_wieder(wurzel: Control, rollen: Array) -> void:
	var baum := Engine.get_main_loop() as SceneTree
	for i in 2:
		await baum.process_frame
	for rolle in rollen:
		if is_instance_valid(rolle):
			(rolle as ScrollContainer).follow_focus = true
	if not is_instance_valid(wurzel) or not wurzel.is_inside_tree():
		return
	var knopf := wurzel.get_viewport().gui_get_focus_owner()
	if knopf == null or not wurzel.is_ancestor_of(knopf):
		return
	# Von innen nach außen; die Lage in der äußeren Liste stimmt erst, wenn die
	# innere sortiert ist.
	var ahn: Node = knopf.get_parent()
	while ahn != null:
		if ahn is ScrollContainer:
			(ahn as ScrollContainer).ensure_control_visible(knopf)
			await baum.process_frame
			if not is_instance_valid(knopf) or not knopf.is_inside_tree() or not is_instance_valid(ahn):
				return
		ahn = ahn.get_parent()


static func _fokus_knoepfe(wurzel: Node) -> Array:
	var liste := []
	for knoten in wurzel.find_children("*", "Control", true, false):
		if not (knoten is BaseButton or knoten is Slider):
			continue
		var knopf := knoten as Control
		if knopf.focus_mode == Control.FOCUS_NONE or not knopf.is_visible_in_tree() or _wird_entfernt(knopf):
			continue
		liste.append(knopf)
	return liste


static func _bedienbar(c: Control) -> bool:
	if c is BaseButton:
		return not (c as BaseButton).disabled
	if c is Slider:
		return (c as Slider).editable
	return true


static func _wird_entfernt(knoten: Node) -> bool:
	while knoten != null:
		if knoten.is_queued_for_deletion():
			return true
		knoten = knoten.get_parent()
	return false


static func _fokus_setzen(wurzel: Control, index: int) -> void:
	if not is_instance_valid(wurzel) or not wurzel.is_inside_tree():
		return
	var besitzer := wurzel.get_viewport().gui_get_focus_owner()
	if besitzer != null and not _wird_entfernt(besitzer):
		return  # schon jemand anderes fokussiert (Fenster, Rückfrage)
	var liste := _fokus_knoepfe(wurzel)
	if liste.is_empty():
		return
	index = clampi(index, 0, liste.size() - 1)
	for i in range(index, liste.size()):
		if _bedienbar(liste[i]):
			(liste[i] as Control).grab_focus()
			return
	for i in range(index - 1, -1, -1):
		if _bedienbar(liste[i]):
			(liste[i] as Control).grab_focus()
			return


## Fokus auf genau diesen Knopf, auch wenn er gesperrt ist: für Aktionen, nach denen
## ein weiterer Druck nichts anderes auslösen darf. Per call_deferred VOR dem Neuaufbau
## anmelden, dann greift fokus_retten nicht mehr. Ein offenes Fenster behält den Fokus.
static func fokus_auf(knopf: BaseButton) -> void:
	if knopf == null or not knopf.is_inside_tree() or knopf.has_meta(FOKUS_EINGESPERRT):
		return
	var besitzer := knopf.get_viewport().gui_get_focus_owner()
	if besitzer != null and not _wird_entfernt(besitzer):
		return
	if knopf.disabled:
		knopf.set_meta(&"fokus_trotz_gesperrt", true)
		knopf.focus_mode = Control.FOCUS_ALL
	if knopf.focus_mode != Control.FOCUS_NONE:
		knopf.grab_focus()


static func fokus_einsperren(fenster: Control) -> Callable:
	var gesperrt: Array = []
	var ruhend: Array = []
	if fenster.is_inside_tree():
		for knoten in fenster.get_tree().root.find_children("*", "Control", true, false):
			var c := knoten as Control
			if c == fenster or fenster.is_ancestor_of(c):
				continue
			if c.focus_mode == Control.FOCUS_NONE:
				# Gesperrter Knopf dahinter: darf beim Entsperren nicht
				# aus dem Fenster heraus fokussierbar werden.
				if c.has_meta(_FOKUS_VORHER) and not c.has_meta(FOKUS_EINGESPERRT):
					c.set_meta(FOKUS_EINGESPERRT, true)
					ruhend.append(c)
				continue
			gesperrt.append([c, c.focus_mode])
			c.focus_mode = Control.FOCUS_NONE
	return func() -> void:
		for eintrag in gesperrt:
			if is_instance_valid(eintrag[0]):
				(eintrag[0] as Control).focus_mode = eintrag[1]
				if eintrag[0] is BaseButton:
					_gesperrt_pruefen(eintrag[0] as BaseButton)
		for c in ruhend:
			if is_instance_valid(c):
				(c as Control).remove_meta(FOKUS_EINGESPERRT)
				_gesperrt_pruefen(c as BaseButton)


## Tastatur-Navigation: den ersten aktiven Button fokussieren, damit man
## jede Szene ohne Maus bedienen kann (Pfeile/Tab bewegen, Enter aktiviert).
## Klaut niemandem den Fokus, wenn schon etwas fokussiert ist.
static func focus_first_button(root: Node) -> void:
	if not root.is_inside_tree():
		return
	var owner := root.get_viewport().gui_get_focus_owner()
	if owner != null and is_instance_valid(owner):
		return
	var button := _find_first_button(root)
	if button != null:
		button.grab_focus.call_deferred()
		_listen_anfang.call_deferred(button)


## Der Startfokus fällt, bevor umbrochene Zeilen ihre Höhe kennen: Eine
## überlaufende Liste scrollt dann zu weit. Steht das Layout, beginnt sie oben.
static func _listen_anfang(knopf: Control) -> void:
	var baum := Engine.get_main_loop() as SceneTree
	for i in 2:
		await baum.process_frame
	if not is_instance_valid(knopf) or not knopf.is_inside_tree() or not knopf.has_focus():
		return
	var eltern := knopf.get_parent()
	while eltern != null:
		if eltern is ScrollContainer:
			(eltern as ScrollContainer).scroll_vertical = 0
			(eltern as ScrollContainer).ensure_control_visible(knopf)
		eltern = eltern.get_parent()


static func _find_first_button(node: Node) -> BaseButton:
	# Kopfzeile, Zurück: nie der Start-Fokus (ganzer Teilbaum).
	if node.has_meta(&"nicht_zuerst"):
		return null
	if node is BaseButton and not (node as BaseButton).disabled \
			and (node as Control).is_visible_in_tree():
		return node
	for child in node.get_children():
		var found := _find_first_button(child)
		if found != null:
			return found
	return null


## Reiter/Auswahlknopf als „gerade gewählt" zeigen: gesperrt (kein erneutes
## Anklicken), aber mit Goldrahmen und Goldschein statt ausgegraut — warm und
## gefüllt, nie mit dem kühlen Fokusring zu verwechseln.
static func als_aktiv(button: Button, aktiv: bool) -> void:
	button.disabled = aktiv
	if aktiv:
		button.add_theme_stylebox_override("disabled", UiHolz.box("knopf_aktiv"))
		button.add_theme_color_override("font_disabled_color", GOLD)
	else:
		button.remove_theme_stylebox_override("disabled")
		button.remove_theme_color_override("font_disabled_color")
