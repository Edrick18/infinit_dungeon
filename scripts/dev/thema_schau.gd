extends Control
## Dev-Werkzeug: Musterbogen des Oberflächen-Themes (UiTheme/UiHolz) — alle
## Knopfzustände nebeneinander, Tafel, Fächer, Felder, Chips, Trennlinie,
## Scrollbalken, Pergament und die Schriftstufen. Zum Ansehen nach Änderungen
## am Thema:
##   godot --path . res://scripts/dev/layout_pruefung.tscn -- --szene=res://scripts/dev/thema_schau.tscn --shot=bild.png

func _ready() -> void:
	var b := Bildschirm.bauen(self, "Thema", &"lager", func() -> void: pass)
	b.setze_untertitel("Untertitel: eine erklärende Zeile unter dem Bildschirmtitel.")
	b.info("Gold: 12345")
	b.info("Taschen: 290/300", UiTheme.TEXT)
	b.info("Vergleich: an", UiTheme.INFO)

	var zustaende := HBoxContainer.new()
	zustaende.add_theme_constant_override("separation", 10)
	b.inhalt.add_child(zustaende)
	var thema := UiTheme.get_theme()
	zustaende.add_child(_knopf("Normal"))
	var hover := _knopf("Maus darüber")
	hover.add_theme_stylebox_override("normal", thema.get_stylebox("hover", "Button"))
	hover.add_theme_color_override("font_color", thema.get_color("font_hover_color", "Button"))
	zustaende.add_child(hover)
	var druck := _knopf("Gedrückt")
	druck.add_theme_stylebox_override("normal", thema.get_stylebox("pressed", "Button"))
	druck.add_theme_color_override("font_color", thema.get_color("font_pressed_color", "Button"))
	zustaende.add_child(druck)
	var fokus := _knopf("Fokus")
	zustaende.add_child(fokus)
	var aktiv := _knopf("Gewählt")
	UiTheme.als_aktiv(aktiv, true)
	zustaende.add_child(aktiv)
	var aus := _knopf("Gesperrt")
	aus.disabled = true
	zustaende.add_child(aus)
	var gefahr := _knopf("Löschen")
	UiTheme.gefahr(gefahr)
	zustaende.add_child(gefahr)

	var spalten := HBoxContainer.new()
	spalten.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spalten.add_theme_constant_override("separation", 12)
	b.inhalt.add_child(spalten)

	# Linke Tafel: Überschrift, Textrollen, Trennlinie, Fächer.
	var links := VBoxContainer.new()
	links.add_theme_constant_override("separation", 6)
	var links_tafel := Bildschirm.tafel(links)
	links_tafel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spalten.add_child(links_tafel)
	links.add_child(Bildschirm.ueberschrift("Überschrift"))
	links.add_child(_text("Text: Der Schaden verteilt sich auf die Schadensarten der Waffe.", UiTheme.TEXT))
	var neben := _text("Nebentext: kleinste Stufe für ganze Sätze.", UiTheme.TEXT)
	neben.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	neben.modulate = UiTheme.BLASS
	links.add_child(neben)
	var rollen := HBoxContainer.new()
	rollen.add_theme_constant_override("separation", 12)
	links.add_child(rollen)
	for rolle in [["Gut", UiTheme.GUT], ["Schlecht", UiTheme.SCHLECHT], ["Info", UiTheme.INFO],
			["Werkstoff", UiTheme.WERKSTOFF], ["Belohnung", UiTheme.BELOHNUNG], ["Achtung", UiTheme.ACHTUNG]]:
		rollen.add_child(_text(rolle[0], rolle[1]))
	links.add_child(HSeparator.new())
	for i in 3:
		var fach := PanelContainer.new()
		var zeile := HBoxContainer.new()
		fach.add_child(zeile)
		var name_label := _text("Fach %d: Heiltrank (×3)" % (i + 1), UiTheme.TEXT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		zeile.add_child(name_label)
		var kaufen := Button.new()
		kaufen.text = "Kaufen (25 G)"
		kaufen.disabled = i == 2
		zeile.add_child(kaufen)
		links.add_child(fach)
	var feld := LineEdit.new()
	feld.placeholder_text = "Eingabefeld"
	links.add_child(feld)
	var schalter := CheckButton.new()
	schalter.text = "Schalter"
	schalter.button_pressed = true
	links.add_child(schalter)
	var regler := HSlider.new()
	regler.value = 70
	links.add_child(regler)

	# Mitte: Liste, die überläuft (Scrollbalken).
	var teile := Bildschirm.scroll_liste()
	for i in 30:
		var eintrag := Button.new()
		eintrag.text = "Listeneintrag %d" % (i + 1)
		eintrag.alignment = HORIZONTAL_ALIGNMENT_LEFT
		teile[1].add_child(eintrag)
	var mitte_tafel := Bildschirm.tafel(teile[0])
	mitte_tafel.custom_minimum_size.x = 260
	spalten.add_child(mitte_tafel)

	# Rechts: kleines Fenster mit Kopfzone, Pergament.
	var rechts := VBoxContainer.new()
	rechts.add_theme_constant_override("separation", 12)
	rechts.custom_minimum_size.x = 340
	spalten.add_child(rechts)
	var fenster := PanelContainer.new()
	fenster.theme = UiTheme.get_theme()
	var seite := VBoxContainer.new()
	seite.add_theme_constant_override("separation", UiTheme.FENSTER_ABSTAND)
	fenster.add_child(seite)
	seite.add_child(Bildschirm.fenster_titel("Hinweis", true))
	var hinweis := _text("Ein kleines Fenster mit Kopfzone und einer Zeile Text.", UiTheme.TEXT)
	hinweis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	seite.add_child(hinweis)
	var ok := Button.new()
	ok.text = "OK"
	seite.add_child(ok)
	rechts.add_child(fenster)
	var pergament := PanelContainer.new()
	pergament.add_theme_stylebox_override("panel", thema.get_stylebox("panel", "TooltipPanel"))
	var tipp := Label.new()
	tipp.theme_type_variation = &"TooltipLabel"
	tipp.text = "Pergament: Bausteine Zauber + Feuer\nKosten: 12 MP"
	pergament.add_child(tipp)
	rechts.add_child(pergament)
	var balken := ProgressBar.new()
	balken.value = 60
	balken.custom_minimum_size.y = 14
	balken.show_percentage = false
	rechts.add_child(balken)
	var chip_reihe := HBoxContainer.new()
	rechts.add_child(chip_reihe)
	for stufe in [1, 20, 60]:
		chip_reihe.add_child(UiHolz.level_chip(stufe))
	fokus.grab_focus.call_deferred()


func _knopf(text: String) -> Button:
	var knopf := Button.new()
	knopf.text = text
	knopf.custom_minimum_size = Vector2(150, 42)
	return knopf


func _text(text: String, farbe: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", farbe)
	return label
