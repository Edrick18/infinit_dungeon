class_name TafelZier
extends Control
## Schmuck auf dem Rahmen einer Gegenstands-Tafel: Eckbeschläge aus Bronze mit
## Steinen in der Seltenheitsfarbe, ab „Magisch“ ein Wappenstein oben, je
## seltener desto reicher. Liegt als zweites Kind im PanelContainer und
## zeichnet über dessen Innenfläche hinaus auf den Rahmen.

const AUSSEN := 4.0   ## so weit außerhalb der Innenfläche liegt die Schmucklinie
const SCHENKEL := 22.0

var _farbe: Color
var _rang: int  ## 0 gewöhnlich … 4 legendär


func _init(farbe: Color, rang: int) -> void:
	_farbe = farbe
	_rang = rang
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size).grow(AUSSEN)
	# Eckbeschläge: zwei Schenkel je Ecke, darauf ein Stein.
	for ecke in 4:
		var links := ecke % 2 == 0
		var oben := ecke < 2
		var p := Vector2(r.position.x if links else r.end.x, r.position.y if oben else r.end.y)
		var laenge := SCHENKEL + 6.0 * _rang
		_leiste(p, p + Vector2(laenge if links else -laenge, 0))
		_leiste(p, p + Vector2(0, laenge if oben else -laenge))
		_stein(p, 6.0 + 0.4 * _rang)
	if _rang < 1:
		return
	# Wappenstein oben mit Flügeln, die mit der Seltenheit wachsen.
	var mitte := Vector2(r.get_center().x, r.position.y)
	var weit := 18.0 + 12.0 * _rang
	_leiste(mitte - Vector2(weit, 0), mitte + Vector2(weit, 0))
	_stein(mitte, 7.5 + 0.5 * _rang)
	if _rang >= 2:
		_stein(Vector2(r.get_center().x, r.end.y), 5.0)
	if _rang >= 3:
		_stein(Vector2(r.position.x, r.get_center().y), 5.0)
		_stein(Vector2(r.end.x, r.get_center().y), 5.0)
	if _rang >= 4:
		_stein(mitte - Vector2(weit * 0.7, 0), 4.0)
		_stein(mitte + Vector2(weit * 0.7, 0), 4.0)


## Bronzeleiste mit dunkler Kante und hellem Grat.
func _leiste(von: Vector2, bis: Vector2) -> void:
	var bronze: Color = Stil3D.PAL["ui_bronze"]
	draw_line(von, bis, Stil3D.PAL["ui_kerbe"], 5.0)
	draw_line(von, bis, bronze.lightened(0.3), 2.0)


## Geschliffener Stein (Raute) in Bronzefassung.
func _stein(mitte: Vector2, radius: float) -> void:
	var bronze: Color = Stil3D.PAL["ui_bronze"]
	var fassung := _raute(mitte, radius + 2.0)
	draw_colored_polygon(fassung, bronze)
	draw_polyline(fassung + PackedVector2Array([fassung[0]]), Stil3D.PAL["ui_kerbe"], 1.5, true)
	draw_colored_polygon(_raute(mitte, radius - 0.5), _farbe.darkened(0.15))
	draw_colored_polygon(PackedVector2Array([mitte + Vector2(0, 1.0 - radius), mitte,
		mitte + Vector2(1.0 - radius, 0)]), _farbe.lightened(0.5))


static func _raute(mitte: Vector2, radius: float) -> PackedVector2Array:
	return PackedVector2Array([mitte + Vector2(0, -radius), mitte + Vector2(radius, 0),
		mitte + Vector2(0, radius), mitte + Vector2(-radius, 0)])
