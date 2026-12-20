class_name Bewegung
extends RefCounted
## Fenster und Tafeln in Bewegung: federnd auf, schnell zu.
## Bewegt wird nur das Aussehen (Anzeige-Verschiebung offset_transform, die auch
## Container nicht zurücksetzen, und Deckkraft), nie Größe oder Ablauf: Ein
## Fenster ist sofort da und bedienbar, und wer es schließt, gibt es im selben
## Aufruf frei wie bisher — das Wegschrumpfen zeigt ein Abbild ohne Eingaben.
## Headless und in Selftests (Blende.sofort) bewegt sich nichts; wer die
## Fensterbewegung in den Optionen ausschaltet (Settings.fensterbewegung),
## bekommt Fenster und Tafeln sofort und ohne Schrumpfen.

const AUF_DAUER := 0.18
const ZU_DAUER := 0.12
## Startgröße je Art: Fenster springen deutlich, volle Bildschirme kaum.
const VON_FENSTER := 0.86
const VON_TAFEL := 0.92
const VON_BILD := 0.97
const ZU_AUF := 0.9

const _LAUF := &"bewegung_tween"
const _SEIT := &"bewegung_seit"


static func an(knoten: Node) -> bool:
	if knoten == null or not knoten.is_inside_tree():
		return false
	var blende := knoten.get_node_or_null(^"/root/Blende")
	if blende == null or blende.sofort:
		return false
	# Zur Laufzeit über den Baum: so kompiliert die Klasse auch ohne Autoload.
	var einstellungen := knoten.get_node_or_null(^"/root/Settings")
	return einstellungen == null or bool(einstellungen.get(&"fensterbewegung"))


## Federnd auf. `dreh` ist der Drehpunkt als Anteil der eigenen Größe,
## `deckung` die Deckkraft zu Beginn. Deckt die Blende noch, wartet die
## Bewegung, bis die neue Szene zu sehen ist.
static func auf(knoten: Control, von := VON_FENSTER, dreh := Vector2(0.5, 0.5), deckung := 0.0) -> void:
	if not an(knoten):
		return
	knoten.set_meta(_SEIT, Engine.get_process_frames())
	knoten.offset_transform_enabled = true
	knoten.offset_transform_pivot_ratio = dreh
	knoten.offset_transform_scale = Vector2(von, von)
	knoten.modulate.a = deckung
	var tween := _lauf(knoten)
	var warten: float = knoten.get_node(^"/root/Blende").verdeckt_noch()
	if warten > 0.0:
		tween.tween_interval(warten)
	tween.tween_property(knoten, "offset_transform_scale", Vector2.ONE, AUF_DAUER) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(knoten, "modulate:a", 1.0, AUF_DAUER * 0.6)
	_anlaufen(knoten.get_tree(), tween)


## Fenster, das sofort oder erst später sichtbar wird (Kampfergebnis wartet
## auf den Tod des Bosses): ploppt bei jedem Erscheinen auf.
static func beim_zeigen(fenster: Control) -> void:
	var zeigen := func() -> void:
		if is_instance_valid(fenster) and fenster.is_visible_in_tree():
			auf(fenster)
	fenster.visibility_changed.connect(zeigen)
	zeigen.call_deferred()


## Tafel, die erst noch eingehängt wird (Gegenstands-Karten).
static func beim_einhaengen(tafel: Control, von := VON_TAFEL) -> void:
	tafel.tree_entered.connect(func() -> void: auf(tafel, von), CONNECT_ONE_SHOT)


## Ebene aus abgedunkeltem Grund und Fenster: Grund blendet ein, Fenster ploppt.
static func ebene_auf(ebene: CanvasLayer) -> void:
	if not an(ebene):
		return
	for kind in ebene.get_children():
		if kind is ColorRect:
			(kind as ColorRect).modulate.a = 0.0
			var tween := _lauf(kind)
			tween.tween_property(kind, "modulate:a", 1.0, AUF_DAUER)
			_anlaufen(kind.get_tree(), tween)
		elif kind is Control:
			auf(kind as Control)


## Schließen: `knoten` (Ebene oder Fenster-Mitte) wird sofort freigegeben wie
## bisher; fürs Auge schrumpft ein Abbild seiner Tafel weg.
static func zu(knoten: Node) -> void:
	var sfx := knoten.get_node_or_null(^"/root/Sfx") if knoten.is_inside_tree() else null
	if sfx != null:
		sfx.fenster_zu()  # klingt nur, wenn Esc geschlossen hat
	if an(knoten):
		_abbild(knoten)
	knoten.queue_free()


static func _lauf(knoten: Node) -> Tween:
	if knoten.has_meta(_LAUF):
		var alt: Tween = knoten.get_meta(_LAUF)
		if alt != null and alt.is_valid():
			alt.kill()
	var tween := knoten.create_tween()
	tween.set_ignore_time_scale(true)  # Kampftempo macht Fenster nicht schneller
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	knoten.set_meta(_LAUF, tween)
	tween.pause()  # _anlaufen startet
	return tween


## Erst zwei Bilder später loslaufen: Das Bild, in dem ein Fenster entsteht
## (oder sein Abbild gelesen wird), dauert lang, und dessen Dauer würde der
## Tween im nächsten Schritt auf einmal abspielen — die Bewegung wäre weg.
static func _anlaufen(baum: SceneTree, tween: Tween) -> void:
	await baum.process_frame
	await baum.process_frame
	if tween.is_valid():
		tween.play()


## Standbild der Tafel aus dem letzten Bild, darunter der Grund des Fensters:
## Beide blenden aus. Ohne Knöpfe, ohne Fokus, ohne Kennzeichen — für Abläufe
## und Tests ist das Fenster schon weg.
static func _abbild(knoten: Node) -> void:
	var grund: ColorRect = null
	var mitte := knoten as Control
	if knoten is CanvasLayer:
		for kind in knoten.get_children():
			if kind is ColorRect:
				grund = kind
			elif kind is Control:
				mitte = kind
	if mitte == null or not mitte.is_visible_in_tree():
		return
	var tafel := mitte
	if mitte is CenterContainer and mitte.get_child_count() > 0:
		tafel = mitte.get_child(0) as Control
	# Im selben Bild geöffnet: Es steht noch nichts davon auf dem Schirm.
	if tafel == null or int(mitte.get_meta(_SEIT, -1)) == Engine.get_process_frames():
		return
	var blende := knoten.get_node(^"/root/Blende")
	if blende.laeuft() or DisplayServer.get_name() == "headless":
		return
	var sicht := knoten.get_viewport()
	var textur := sicht.get_texture()
	var bild := textur.get_image() if textur != null else null
	if bild == null or bild.is_empty():
		return
	var flaeche := tafel.get_global_rect()
	var mass := Vector2(bild.get_size()) / sicht.get_visible_rect().size
	var pixel := Rect2i(Rect2(flaeche.position * mass, flaeche.size * mass)) \
		.intersection(Rect2i(Vector2i.ZERO, bild.get_size()))
	if pixel.size.x < 2 or pixel.size.y < 2:
		return
	var stueck := bild.get_region(pixel)
	stueck.convert(Image.FORMAT_RGB8)

	# Knapp unter der alten Ebene: ein sofort folgendes Fenster liegt darüber.
	var ebene := CanvasLayer.new()
	var traeger := knoten if knoten is CanvasLayer else knoten.get_parent()
	ebene.layer = (traeger as CanvasLayer).layer - 1 if traeger is CanvasLayer else 1
	knoten.get_parent().add_child(ebene)
	var dunkel: ColorRect = null
	if grund != null:
		dunkel = ColorRect.new()
		dunkel.color = grund.color
		dunkel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dunkel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # vor add_child
		ebene.add_child(dunkel)
	var abbild := TextureRect.new()
	abbild.texture = ImageTexture.create_from_image(stueck)
	abbild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	abbild.mouse_filter = Control.MOUSE_FILTER_IGNORE
	abbild.position = flaeche.position
	abbild.size = flaeche.size
	abbild.pivot_offset_ratio = Vector2(0.5, 0.5)
	ebene.add_child(abbild)
	var tween := _lauf(abbild)
	tween.tween_property(abbild, "scale", Vector2(ZU_AUF, ZU_AUF), ZU_DAUER) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(abbild, "modulate:a", 0.0, ZU_DAUER)
	if dunkel != null:
		tween.parallel().tween_property(dunkel, "modulate:a", 0.0, ZU_DAUER)
	tween.tween_callback(ebene.queue_free)
	_anlaufen(ebene.get_tree(), tween)
