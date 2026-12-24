class_name DruckSperre
extends Node
## Hält Bestätigen, [E] und Klick noch kurz zurück, nachdem ein Fenster zugegangen ist.
## Ein zweiter, schneller Druck träfe sonst, was gerade den Fokus zurückbekommen hat
## (im Rastlager „Weiter hinab“), das nächste Fenster oder den Ort vor dem Helden.

const DAUER_MS := 400

var _bis := 0


static func starten(eltern: Node) -> void:
	var sperre := DruckSperre.new()
	sperre._bis = Time.get_ticks_msec() + DAUER_MS
	eltern.add_child(sperre)


## Läuft vor den Knöpfen und vor _unhandled_input der Szene.
func _input(event: InputEvent) -> void:
	if Time.get_ticks_msec() < _bis and ist_druck(event):
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() >= _bis:
		queue_free()


static func ist_druck(event: InputEvent) -> bool:
	return event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"interact") \
		or (event is InputEventMouseButton and event.is_pressed())
