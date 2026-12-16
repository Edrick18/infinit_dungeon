class_name BeuteSchild
extends PanelContainer
## Namensschild einer Beute im Dungeon: dunkles Feld, Name in der
## Seltenheitsfarbe, Rand in derselben Farbe. Es steigt über dem Fundort auf,
## folgt ihm im Bild (die Kamera läuft mit dem Helden) und blendet aus.

const STEIGT := 30.0       ## Bildpunkte, um die das Schild aufsteigt
const STEIGT_ZEIT := 0.5
const STEHT := 3.8
const BLENDET := 0.6
const GROESSE := 21        ## Schriftgröße des Namens

var _ort: Callable  ## () -> Vector2: Bildschirmpunkt des Fundorts
var _zeit := 0.0
var _schlange := 0  ## so viele Schilder stehen schon an dieser Stelle (stapeln nach oben)


## Schild zeigen: `eltern` = Bildschirm-Layer, `ort` liefert den Bildpunkt über
## dem Fundort, `versatz` rückt es nach oben, falls dort schon eines steht.
static func zeigen(eltern: Control, text: String, farbe: Color, ort: Callable, versatz := 0) -> BeuteSchild:
	var schild := BeuteSchild.new()
	schild._ort = ort
	schild._schlange = versatz
	schild.mouse_filter = Control.MOUSE_FILTER_IGNORE
	schild.z_index = 20
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UiTheme.KERBE, 0.88)
	box.border_color = farbe
	box.set_border_width_all(2)
	box.border_width_bottom = 3
	box.set_corner_radius_all(4)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	schild.add_theme_stylebox_override("panel", box)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", GROESSE)
	label.add_theme_color_override("font_color", farbe.lightened(0.15))
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_outline_color", Color(UiTheme.KERBE, 0.9))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	schild.add_child(label)
	eltern.add_child(schild)
	schild.modulate.a = 0.0
	return schild


func _process(delta: float) -> void:
	_zeit += delta
	var gesamt := STEHT + BLENDET
	if _zeit >= gesamt:
		queue_free()
		return
	var anlauf := clampf(_zeit / STEIGT_ZEIT, 0.0, 1.0)
	var steigt := (1.0 - pow(1.0 - anlauf, 3.0)) * STEIGT
	pivot_offset = size * 0.5
	var pop := 0.6 + 0.4 * (1.0 - pow(1.0 - minf(1.0, _zeit / 0.18), 2.0))
	scale = Vector2.ONE * pop
	modulate.a = minf(1.0, _zeit / 0.12) * (1.0 - clampf((_zeit - STEHT) / BLENDET, 0.0, 1.0))
	var punkt: Vector2 = _ort.call()
	position = punkt - size * 0.5 - Vector2(0, steigt + _schlange * (size.y + 4.0))
