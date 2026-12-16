class_name BefehlsFenster
extends RefCounted
## Befehlsfenster des Kampfs (Host + Co-op-Gast): die Befehle stehen als flache
## Zeilen in einem Bronzefenster, vor der gewählten Zeile steht ein Zeiger.
## Die Befehls-Symbole sind aus Zeichenmustern gemalt (keine Bilddateien).

## Rand des Fensters ringsum (kleiner als bei den Tafeln: die Zeilen sind flach).
const RAND := 10

## Zeichenmuster 12 × 12. Buchstaben » Palettenfarbe (FARBEN), Punkt = leer.
const MUSTER := {
	"angriff": [
		".........ww.",
		"........wws.",
		".......wws..",
		"......wws...",
		".....wws....",
		".g..wws.....",
		".gwwws......",
		"..gws.......",
		"..bgg.......",
		".bb.gg......",
		"bb..........",
		"b...........",
	],
	"skill": [
		".....gg.....",
		".....gg.....",
		"....gggg....",
		"....gwgg....",
		"gggggwgggggg",
		".ggggwggggg.",
		"..gggggggg..",
		"...gggggg...",
		"...gggggg...",
		"..ggg..ggg..",
		"..gg....gg..",
		".g........g.",
	],
	"verteidigen": [
		".gggggggggg.",
		".gwsssssssg.",
		".gwsssssssg.",
		".gwssggsssg.",
		".gwsggggssg.",
		".gwssggsssg.",
		".gwsssssssg.",
		"..gsssssssg.",
		"..gssssssg..",
		"...gsssssg..",
		"....gsssg...",
		".....ggg....",
	],
	"konzentrieren": [
		"....mmmm....",
		"..mm....mm..",
		".m........m.",
		".m...ww...m.",
		"m...wmmw...m",
		"m..wmmmmw..m",
		"m..wmmmmw..m",
		"m...wmmw...m",
		".m...ww...m.",
		".m........m.",
		"..mm....mm..",
		"....mmmm....",
	],
	"item": [
		"....bbbb....",
		"....bggb....",
		".....ww.....",
		".....ww.....",
		"....w..w....",
		"...w....w...",
		"..wrrrrrrw..",
		"..wrwrrrrw..",
		"..wrwrrrrw..",
		"..wrrrrrrw..",
		"...wrrrrw...",
		"....wwww....",
	],
	"waffe": [
		"........g...",
		"........gg..",
		".ggggggggg..",
		".gggggggggg.",
		"........gg..",
		"........g...",
		"...g........",
		"..gg........",
		"..ggggggggg.",
		".gggggggggg.",
		"..gg........",
		"...g........",
	],
	"fliehen": [
		"......bbbb..",
		".....bbbbb..",
		".....bbbb...",
		".....bbbb...",
		".ww..bbbb...",
		".....bbbbb..",
		"ww...bbbbb..",
		".....bbbbbb.",
		".ww..bbbbbbb",
		".....bbbbbbb",
		".....gggggg.",
		"............",
	],
	"zurueck": [
		"............",
		"....g.......",
		"...gg.......",
		"..ggg.......",
		".gggggggg...",
		"..ggg...gg..",
		"...gg....gg.",
		"....g....gg.",
		".........gg.",
		"........gg..",
		".....gggg...",
		"............",
	],
}

const FARBEN := {"w": "weiss", "s": "ruestung", "g": "gold", "b": "braun_hell", "m": "ui_info", "r": "warnrot"}

static var _symbole: Dictionary = {}
static var _theme: Theme


static func symbol(art: String) -> ImageTexture:
	if _symbole.has(art):
		return _symbole[art]
	var zeilen: Array = MUSTER[art]
	var img := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	var kontur := UiTheme.KERBE
	# Erst die dunkle Kontur um jeden Bildpunkt, dann die Farben darüber.
	for y in zeilen.size():
		for x in (zeilen[y] as String).length():
			if (zeilen[y] as String)[x] != ".":
				for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 1), Vector2i(1, 2)]:
					img.set_pixel(x + d.x, y + d.y, kontur)
	for y in zeilen.size():
		for x in (zeilen[y] as String).length():
			var z: String = (zeilen[y] as String)[x]
			if z != ".":
				img.set_pixel(x + 1, y + 1, Stil3D.farbe(FARBEN[z]))
	img.resize(18, 18, Image.INTERPOLATE_NEAREST)
	_symbole[art] = ImageTexture.create_from_image(img)
	return _symbole[art]


## Befehls-Knopf beschriften: Symbol davor, Text links.
static func befehl(knopf: Button, art: String) -> void:
	knopf.icon = symbol(art)
	knopf.alignment = HORIZONTAL_ALIGNMENT_LEFT


static func _zeile(farbe: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = farbe
	box.set_corner_radius_all(4)
	box.content_margin_left = 18  # Platz für den Zeiger
	box.content_margin_right = 8
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	return box


## Theme des Fensters: flache Zeilen. Der Fokusrahmen bleibt der des Spiels.
static func theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	var leer := _zeile(Color(0, 0, 0, 0))
	var hell := _zeile(Color(UiTheme.MESSING, 0.2))
	var druck := _zeile(Color(UiTheme.KERBE, 0.7))
	for art in ["normal", "disabled"]:
		_theme.set_stylebox(art, "Button", leer)
	_theme.set_stylebox("hover", "Button", hell)
	_theme.set_stylebox("pressed", "Button", druck)
	_theme.set_constant("h_separation", "Button", 8)
	return _theme


## Das Fenster um die Befehlsspalte; der Zeiger liegt darin obenauf.
static func rahmen(inhalt: Control) -> PanelContainer:
	var fenster := PanelContainer.new()
	fenster.size_flags_vertical = Control.SIZE_SHRINK_END
	fenster.add_theme_stylebox_override("panel", UiHolz.box_mit_rand("tafel", RAND))
	fenster.theme = theme()
	fenster.add_child(inhalt)
	fenster.add_child(Zeiger.new())
	return fenster


## Dreieck vor dem Befehl, der gerade den Tastatur-Fokus hat.
class Zeiger:
	extends Control

	var _ziel := Rect2()
	var _zeit := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_zeit += delta
		var neu := Rect2()
		var knopf := get_viewport().gui_get_focus_owner() as Button
		if knopf != null and get_parent().is_ancestor_of(knopf):
			neu = knopf.get_global_rect()
			neu.position -= global_position
		if neu != _ziel or neu.size != Vector2.ZERO:
			_ziel = neu
			queue_redraw()

	func _draw() -> void:
		if _ziel.size == Vector2.ZERO:
			return
		var x := _ziel.position.x + 4.0 + sin(_zeit * 6.0) * 1.5
		var y := _ziel.position.y + _ziel.size.y * 0.5
		if y < 0.0 or y > size.y:
			return
		var spitze := PackedVector2Array([Vector2(x, y - 6.0), Vector2(x + 9.0, y), Vector2(x, y + 6.0)])
		draw_polyline(PackedVector2Array([spitze[0], spitze[1], spitze[2], spitze[0]]), UiTheme.KERBE, 3.0, true)
		draw_colored_polygon(spitze, UiTheme.TEXT_HELL)
