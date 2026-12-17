class_name GegenstandVorschau
extends VBoxContainer
## Große, sich langsam drehende 3D-Ansicht dessen, was die Schmiede aus der
## gewählten Art machen kann: Die möglichen Basen wechseln sich ab, der Name
## steht darunter. Licht wie die Porträts, gedrosselt wie die FigurenVorschau.

const BILDRATE := 30.0
const WECHSEL := 2.6  ## Sekunden je Gegenstand
const TEMPO := 45.0  ## Grad je Sekunde
const RAND := 1.3  ## Luft um den Gegenstand

var _vp: SubViewport
var _halter: Node3D
var _kamera: Camera3D
var _name: Label
var _basen: Array = []
var _stufe := 1
var _index := 0
var _seit := 0.0
var _takt := 0.0


func _init(groesse := Vector2i(280, 220)) -> void:
	add_theme_constant_override("separation", 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rahmen := SubViewportContainer.new()
	rahmen.stretch = true
	rahmen.custom_minimum_size = Vector2(groesse)
	rahmen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rahmen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rahmen)
	_vp = SubViewport.new()
	_vp.size = groesse
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	rahmen.add_child(_vp)
	PortraitStudio.licht_aufbauen(_vp)
	_halter = Node3D.new()
	_vp.add_child(_halter)
	_kamera = Camera3D.new()
	_kamera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_vp.add_child(_kamera)
	_name = Label.new()
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", 16)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name)


## Welche Basen gezeigt werden (in der Optik der Stufe); bleibt die Auswahl
## gleich, läuft sie weiter.
func setze(basen: Array, stufe := 1) -> void:
	var ids := func(b: ItemBase) -> StringName: return b.id
	if basen.map(ids) == _basen.map(ids) and stufe == _stufe:
		return
	_stufe = stufe
	_basen = basen.duplicate()
	_index = 0
	_zeigen()


## Der gerade gezeigte Gegenstand (null ohne Auswahl).
func gezeigt() -> ItemBase:
	return _basen[_index] if not _basen.is_empty() else null


## Zum nächsten Gegenstand der Auswahl.
func weiter() -> void:
	if _basen.size() > 1:
		_index = (_index + 1) % _basen.size()
		_zeigen()


func _zeigen() -> void:
	for kind in _halter.get_children():
		_halter.remove_child(kind)
		kind.queue_free()
	_seit = 0.0
	var base := gezeigt()
	_name.text = "" if base == null else base.display_name
	if base != null:
		var figur := GegenstandIcons.bauen(base, _stufe)
		var box := FigurenBau.umriss_lokal(figur)
		figur.position = -box.get_center()
		_halter.add_child(figur)
		_halter.rotation_degrees.y = -30.0
		# Beim Drehen zeigt sich auch die Tiefe als Breite: größtes Maß rahmt.
		_kamera.size = maxf(box.size.y, maxf(box.size.x, box.size.z)) * RAND
		var pos := Vector3(0.0, 0.9, 4.0)
		_kamera.transform = Transform3D(Basis.looking_at(-pos, Vector3.UP), pos)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _process(delta: float) -> void:
	if _basen.is_empty() or not is_visible_in_tree():
		return
	_halter.rotation_degrees.y = wrapf(_halter.rotation_degrees.y + TEMPO * delta, -180.0, 180.0)
	_seit += delta
	if _seit >= WECHSEL:
		weiter()
	_takt += delta
	if not Stil3D.bild_faellig(_takt, BILDRATE):
		return
	_takt = fmod(_takt, 1.0 / BILDRATE)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
