class_name Kugel
extends ProgressBar
## Lebens- oder Mana-Kugel eines Helden im Kampf: Flüssigkeit füllt von unten,
## Zahl in der Mitte, Bronzering außen. Bleibt ein ProgressBar (value,
## max_value, schild wie bei KampfUi.Balken), nur anders gezeichnet.

const DURCHMESSER := 52.0
## Ab diesem Anteil leuchtet der Ring der Lebenskugel warnrot.
const KRITISCH := 0.25
const PUNKTE := 40

var _farbe: Color
var _warnt: bool
var _zahl: Label

## Schild-HP (Status SHIELD): hellblauer Bogen am Rand, Zahl „+N“.
var schild := 0:
	set(wert):
		if wert == schild:
			return
		schild = maxi(0, wert)
		_neu(0.0)


func _init(farbe: Color, warnt := false) -> void:
	_farbe = farbe
	_warnt = warnt
	show_percentage = false
	custom_minimum_size = Vector2(DURCHMESSER, DURCHMESSER)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("background", StyleBoxEmpty.new())
	add_theme_stylebox_override("fill", StyleBoxEmpty.new())
	_zahl = Label.new()
	_zahl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_zahl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zahl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_zahl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_zahl.grow_vertical = Control.GROW_DIRECTION_BOTH
	_zahl.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_MARKE)
	_zahl.add_theme_constant_override("outline_size", 4)
	_zahl.add_theme_color_override("font_outline_color", Color(UiTheme.KERBE, 0.95))
	_zahl.add_theme_constant_override("line_spacing", -3)
	_zahl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_zahl)
	value_changed.connect(_neu)
	changed.connect(_neu.bind(0.0))
	_neu(0.0)


# Range meldet Wertänderungen nur im Baum — beim Einhängen nachziehen.
func _ready() -> void:
	_neu(0.0)


func _neu(_wert: float) -> void:
	_zahl.text = "%d\n%d" % [roundi(value), roundi(max_value)]
	if schild > 0:
		_zahl.text = "%d +%d\n%d" % [roundi(value), schild, roundi(max_value)]
	queue_redraw()


func _draw() -> void:
	var mitte := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	var innen := r - 3.0
	var anteil := clampf(value / maxf(1.0, max_value), 0.0, 1.0)
	draw_circle(mitte, r, UiTheme.KERBE)
	draw_circle(mitte, innen, _farbe.darkened(0.78))
	if anteil >= 0.999:
		draw_circle(mitte, innen, _farbe)
	elif anteil > 0.02:
		var d := clampf((innen - 2.0 * innen * anteil) / innen, -1.0, 1.0)
		var a := asin(d)
		var punkte := PackedVector2Array()
		for i in PUNKTE + 1:
			var w := lerpf(a, PI - a, float(i) / PUNKTE)
			punkte.append(mitte + Vector2(cos(w), sin(w)) * innen)
		draw_colored_polygon(punkte, _farbe)
		draw_line(punkte[PUNKTE], punkte[0], _farbe.lightened(0.45), 1.5, true)
	# Glasglanz oben links.
	draw_circle(mitte + Vector2(-innen * 0.34, -innen * 0.4), innen * 0.2, Color(Stil3D.PAL["weiss"], 0.16))
	if schild > 0 and max_value > 0.0:
		var bogen := TAU * clampf(schild / max_value, 0.0, 1.0)
		draw_arc(mitte, innen - 1.0, -PI * 0.5, -PI * 0.5 + bogen, PUNKTE, Stil3D.PAL["ui_schild"], 3.0, true)
	var ring: Color = Stil3D.PAL["ui_bronze"]
	if _warnt and value > 0.0 and anteil <= KRITISCH:
		ring = UiTheme.ACCENT
	draw_arc(mitte, r - 1.8, 0.0, TAU, PUNKTE, ring, 2.4, true)
	draw_arc(mitte, r - 2.0, PI * 1.05, PI * 1.6, 16, ring.lightened(0.45), 1.4, true)
