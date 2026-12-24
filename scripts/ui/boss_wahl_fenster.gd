class_name BossWahlFenster
extends CanvasLayer
## Fenster „Belohnung wählen“ nach dem ersten Sieg über einen Boss des Haupt-Dungeons
## (BossWahl): drei offen gezeigte Angebote, ein Druck nimmt eines. Es steht über
## Rastlager und Stadt, sobald GameState.boss_wahlen etwas enthält, und hat keinen
## Rückweg: Ohne Wahl kommt es beim nächsten Betreten wieder. Mehrere offene Wahlen
## folgen aufeinander. Im Co-op ist es rein lokal und hält niemanden auf.

const EBENE := 88  ## wie die anderen Fenster vor der Welt; Netz-Fragen liegen darüber
## So lange nach dem Erscheinen zählt kein Druck: Wer das Sieg-Fenster wegdrückt,
## wählt damit nichts.
const SPERRE_MS := DruckSperre.DAUER_MS
const ICON := 30
const GESCHUETZT := "\u00a0"  ## Leerzeichen, an dem keine Zeile umbricht
## Breite der Item-Karte samt Abstand zum Fenster und zum Bildrand.
const KARTE_PLATZ := ItemInfo.KARTE_BREITE + 2 * ItemInfo.RAHMEN_RAND + BeuteZeile.LUFT + BeuteZeile.BILDRAND

var _danach := Callable()       ## nach der letzten Wahl
var _studio: PortraitStudio
var _mitte: Control = null
var _erster: Button = null
var _fokus_vorher: Control = null
var _freigeben := Callable()
var _gesperrt_bis := 0


## Offenes Fenster unter `eltern` oder null.
static func offenes(eltern: Node) -> BossWahlFenster:
	for kind in eltern.get_children():
		if kind is BossWahlFenster and not kind.is_queued_for_deletion():
			return kind
	return null


## Zeigt das Fenster, wenn eine Wahl offen ist (sonst null).
static func pruefen(eltern: Node, danach := Callable()) -> BossWahlFenster:
	if not eltern.is_inside_tree() or GameState.boss_wahlen.is_empty():
		return null
	var fenster := offenes(eltern)
	if fenster == null:
		fenster = BossWahlFenster.new()
		fenster._danach = danach
		eltern.add_child(fenster)
	return fenster


## Nimmt ein offenes Fenster weg, ohne zu wählen (die Wahl bleibt im Spielstand).
static func schliessen(eltern: Node) -> void:
	var fenster := offenes(eltern)
	if fenster != null:
		fenster._schliessen()


## Zählt ein Druck gerade (Sperre vorbei)? Auch für die KI-Brücke.
func bereit() -> bool:
	return Time.get_ticks_msec() >= _gesperrt_bis


func _ready() -> void:
	layer = EBENE
	_fokus_vorher = get_viewport().gui_get_focus_owner()
	_studio = PortraitStudio.new()
	_studio.bauen_verzoegern = true
	add_child(_studio)
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.KERBE, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_zeigen()


## Kein Fokus (Szene oder Netz-Frage hat ihn genommen): der erste Knopf holt ihn.
func _process(_delta: float) -> void:
	if get_viewport().gui_get_focus_owner() == null and is_instance_valid(_erster) \
			and _erster.focus_mode != Control.FOCUS_NONE:
		_erster.grab_focus()


## Läuft vor den Knöpfen: schluckt Tasten und Klicks aus dem Fenster davor.
func _input(event: InputEvent) -> void:
	if not bereit() and DruckSperre.ist_druck(event):
		get_viewport().set_input_as_handled()


## Was die Knöpfe nicht brauchen (Esc, Inventar …), erreicht die Szene nicht.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		get_viewport().set_input_as_handled()


## Baut das Fenster für die älteste offene Wahl.
func _zeigen() -> void:
	var wahl: Dictionary = GameState.boss_wahlen[0]
	var fenster := Bildschirm.fenster(self)
	_mitte = fenster["mitte"]
	# Schmales Bild oder große Oberfläche: Das Fenster rückt nach links, damit die
	# Item-Karte rechts daneben Platz hat.
	var breite := get_viewport().get_visible_rect().size.x
	_mitte.offset_right = -clampf(2.0 * KARTE_PLATZ + Bildschirm.FENSTER_BREITE - breite, 0.0,
		maxf(0.0, breite - Bildschirm.FENSTER_BREITE - 2.0 * BeuteZeile.BILDRAND))
	var tafel: PanelContainer = fenster["tafel"]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.FENSTER_ABSTAND)
	tafel.add_child(box)
	box.add_child(Bildschirm.fenster_titel(Loc.pick("Belohnung wählen", "Choose a reward"), true))
	box.add_child(_zeile(_anlass(wahl), UiTheme.TEXT))
	_erster = null
	for was in BossWahl.ANGEBOTE:
		if not BossWahl.hat(wahl, was):
			continue
		var knopf := Button.new()
		knopf.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		knopf.custom_minimum_size = Vector2(0, 46)
		knopf.texture_filter = UiHolz.ICON_FILTER_KNOPF
		knopf.add_theme_constant_override("icon_max_width", ICON)
		knopf.pressed.connect(_nehmen.bind(wahl, was))
		match was:
			BossWahl.TEIL:
				box.add_child(_teil_zeile(wahl["teil"], knopf, tafel))
			BossWahl.RUNE:
				box.add_child(_rune_zeile(wahl["rune"], knopf))
			BossWahl.BUENDEL:
				box.add_child(_buendel_zeile(wahl["buendel"], knopf))
		if _erster == null:
			_erster = knopf
	_gesperrt_bis = Time.get_ticks_msec() + int(Blende.verdeckt_noch() * 1000.0) + SPERRE_MS
	_freigeben = UiTheme.fokus_einsperren(_mitte)
	_erster.grab_focus.call_deferred()
	Sfx.play(&"menue")


## Das Teil wie eine Zeile im Sieg-Fenster: Marken darunter, und mit Fokus oder Maus
## auf dem Knopf steht daneben die Item-Karte mit dem Vergleich zum Getragenen.
func _teil_zeile(teil: ItemInstance, knopf: Button, tafel: Control) -> Control:
	knopf.text = "%s (%s, Lv\u00a0%d)" % [teil.get_display_name(), LootGenerator.rarity_name(teil.rarity), teil.item_level]
	knopf.add_theme_color_override("font_color", LootGenerator.RARITY_COLORS[teil.rarity])
	knopf.icon = GegenstandIcons.textur_item(_studio, teil)
	var zeile := BeuteZeile.bauen(teil, _studio, tafel)
	zeile.focus_mode = Control.FOCUS_NONE  # der Knopf darin trägt den Fokus
	zeile.inhalt.add_child(knopf)
	for i in teil.affixes.size():
		if teil.affixes[i].boss_id != &"":
			zeile.inhalt.add_child(_zeile(ItemInfo.affix_text(teil, i), UiTheme.TEXT_DIM))
	var marken := BeuteMarken.marken(teil, GameState.eigene_helden())
	marken["neu"] = BeuteMarken.ist_neu(teil, GameState.gefundenes())
	zeile.marken_zeigen(marken)
	knopf.focus_entered.connect(zeile.karte_zeigen)
	knopf.focus_exited.connect(zeile.karte_weg)
	knopf.mouse_entered.connect(zeile.karte_zeigen)
	zeile.mouse_exited.connect(func() -> void:
		if knopf.has_focus():
			zeile.karte_zeigen())
	return zeile


func _rune_zeile(rune: StringName, knopf: Button) -> Control:
	var seltenheit: int = MaterialLibrary.RUNEN_RARITAET[rune]
	knopf.text = "1 × %s" % MaterialLibrary.display_name(rune)
	knopf.add_theme_color_override("font_color", LootGenerator.RARITY_COLORS[seltenheit])
	knopf.icon = VorratIcons.material(_studio, rune)
	return _gruppe(knopf, Loc.pick("Beim Schmieden: mindestens %s", "When forging: at least %s")
		% LootGenerator.rarity_name(seltenheit))


func _buendel_zeile(buendel: Dictionary, knopf: Button) -> Control:
	knopf.text = Loc.pick("Splitter und Werkstoffe", "Shards and materials")
	knopf.add_theme_color_override("font_color", UiTheme.WERKSTOFF)
	knopf.icon = VorratIcons.material(_studio, buendel.keys()[0])
	var teile: Array[String] = []
	for id: StringName in buendel:
		teile.append(("%d × %s" % [int(buendel[id]), MaterialLibrary.display_name(id)]).replace(" ", GESCHUETZT))
	return _gruppe(knopf, ", ".join(teile))  # umbrochen wird nur zwischen den Sorten


static func _gruppe(knopf: Button, text: String) -> Control:
	var gruppe := VBoxContainer.new()
	gruppe.add_theme_constant_override("separation", 0)
	gruppe.add_child(knopf)
	gruppe.add_child(_zeile(text, UiTheme.TEXT_DIM))
	return gruppe


static func _zeile(text: String, farbe: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", farbe)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## Wofür es die Wahl gibt. Ein Co-op-Gast kann über einen Boss hinaus gewachsen sein,
## den er nicht selbst besiegt hat: Dann steht da nur der neue Einstieg.
static func _anlass(wahl: Dictionary) -> String:
	var ebene := int(wahl["ebene"])
	if bool(wahl.get("nur_einstieg", false)):
		return Loc.pick("Einstieg erreicht: Ebene %d", "Entry reached: floor %d") % (ebene + 2)
	return Loc.pick("Erster Sieg auf Ebene %d: %s", "First victory on floor %d: %s") % [ebene + 1, _boss_name(wahl)]


## Name mit Rolle bei einem großen Boss, sonst der Grundtyp.
static func _boss_name(wahl: Dictionary) -> String:
	var gross := GrosseBosse.auf_ebene(int(wahl["ebene"]))
	if gross != &"":
		return GrosseBosse.anzeige_name(gross)
	var art := EnemyLibrary.get_archetype(wahl["boss"])
	return art.display_name if art != null else Loc.pick("Boss", "Boss")


## Bucht das Angebot und speichert im selben Zug. Ein zweiter Druck auf dieselbe
## Wahl tut nichts: Sie ist dann nicht mehr die älteste offene.
func _nehmen(wahl: Dictionary, was: StringName) -> void:
	if not bereit() or GameState.boss_wahlen.is_empty() \
			or not is_same(GameState.boss_wahlen[0], wahl) or not GameState.boss_wahl_nehmen(0, was):
		return
	GameState.save_game()
	Sfx.play(&"bestaetigen")
	if not GameState.boss_wahlen.is_empty():
		_freigeben.call()
		Bewegung.zu(_mitte)
		_zeigen()
		return
	_schliessen()
	DruckSperre.starten(get_parent())
	if _danach.is_valid():
		_danach.call()


func _schliessen() -> void:
	_freigeben.call()
	Bewegung.zu(self)
	if is_instance_valid(_fokus_vorher) and _fokus_vorher.is_visible_in_tree() \
			and _fokus_vorher.focus_mode != Control.FOCUS_NONE:
		_fokus_vorher.grab_focus()
