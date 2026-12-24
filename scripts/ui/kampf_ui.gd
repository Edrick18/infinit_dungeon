class_name KampfUi
extends RefCounted
## Gemeinsame Bausteine der Kampf-UI (Host + Co-op-Gast): unterer Bereich
## mit Meldungsfenster über den Helden, je Held ein Platz in der Arena zwischen
## Lebens- und Mana-Kugel, goldener Rahmen für den Helden am Zug, rechts das
## Befehlsfenster.

const HP_GUT: Color = Stil3D.PAL["hp_gut"]
const HP_MITTEL: Color = Stil3D.PAL["gold"]
const HP_KRITISCH: Color = Stil3D.PAL["warnrot"]
const MP_FARBE: Color = Stil3D.PAL["mana"]
const LOG_HOEHE := 60
## Breite des Meldungsfensters über der Arena.
const LOG_BREITE := 820.0
## Platz der Heldenfigur in der Arena (unsichtbarer Platzhalter über der Karte).
const HELD_PLATZ := Vector2(88, 88)
## Befehlsspalte: höchstens so hoch wie das volle Befehlsmenü (Kopf + 8
## Knöpfe), höchstens so breit, bevor lange Namen umbrechen.
const AKTIONEN_MAX_HOEHE := 360.0
const AKTIONEN_MAX_BREITE := 300.0
## Rand oben + unten der Kampf-Oberfläche (battle_scene/coop_battle_scene).
const KAMPF_RAND_Y := 24.0
## Rand links + rechts der Kampf-Oberfläche.
const KAMPF_RAND_X := 32.0
## Jeder Figur-Platzhalter der Gegnerreihe trägt seine Höchstbreite (Meta
## &"max_breite", Bildpunkte = Panelbreite + Abstand). Die Bühne verkleinert
## die Figuren danach aber erst, wenn sie gemessen nicht mehr passen (Bildrand
## oder Überlappung, KampfBuehne3D._reihe_eng) — unabhängig von der Gegnerzahl.
## Ab FIGUR_BREITE_AB Gegnern (Teilung, Verstärkung, Boss mit Begleitern) ist
## das Boss-Panel (Meta &"boss_panel") BOSS_PANEL_BREITE-mal so breit wie
## vorgesehen, damit der Boss auch verkleinert in Höhe und Fläche die größte
## Figur bleibt. Weniger Gegner: Panels unverändert.
const FIGUR_BREITE_AB := 7
const BOSS_PANEL_BREITE := 1.4
## So breit ist die Spalte eines großen Bosses, der Begleiter neben sich hat:
## Sein Körper füllt die Höhe unter dem Meldungsfenster und braucht den Platz.
const HAUPT_BREITE := 300.0
## Wunschbreite eines Gegner-Panels: Darin stehen Rüstung und Magie im Schild
## in EINER Zeile, die Tafel bleibt flach. Bis SCHILD_WUNSCH_BIS Gegner und
## wenn die Reihe so in die Bildbreite passt, sonst gelten die Sollbreiten:
## Ab 6 schöbe die breitere Reihe breite Figuren über den Bildrand, und die
## Bühne müsste sie verkleinern.
const SCHILD_WUNSCH := 204.0
const SCHILD_WUNSCH_BIS := 5
## Innenrand des Gegner-Schilds links und rechts.
const SCHILD_RAND := 4.0
## Begleiter eines großen Bosses ab FIGUR_BREITE_AB Gegnern: Figurenplatz
## höchstens so groß, gemessen an der Spalte. Breite Körper (Spinnen, etwa das
## Anderthalbfache ihres Platzes) bleiben so in ihr und kleiner als der Boss.
const BEGLEITER_PLATZ := 0.66
## Luft zwischen Figur-Platzhalter und Schild (Anteil der Figurgröße): Durch
## den Blick von schräg oben ragen die Füße unter den Platz — ohne Luft
## verdeckt die Tafel sie.
const FIGUR_LUFT := 0.16
## So hoch bleibt die Befehlsspalte mindestens.
const AKTIONEN_MIN_HOEHE := 160.0
## Höhe der Regelzeile großer Bosse im Gegner-Schild, samt Zeilenabstand.
const REGEL_HOEHE := 18
const REGEL_UEBERHANG := 15.0  ## je Seite über die Heldenkarte hinaus


## Unter 720 Bildpunkten Höhe (Oberfläche größer gestellt) rückt der Kampf
## zusammen: Figurenplätze und Abstände schrumpfen. Am
## Bildschirm bleiben die Figuren dabei etwa so groß wie bei 100 %.
static func hoehen_faktor(knoten: Node) -> float:
	return clampf(knoten.get_viewport().get_visible_rect().size.y / 720.0, 0.7, 1.0)


## Faktor für die Figurenplätze: bei sehr niedrigem Bild noch etwas knapper,
## damit auch ein Boss und die Heldenkarten darunter ins Bild passen.
static func figur_faktor(knoten: Node) -> float:
	var f := hoehen_faktor(knoten)
	return f if f > 0.8 else f * 0.88


## Niedriges Bild: Beim Gast wächst das Gegnerfeld mit seinem Inhalt, dort
## stehen die Abwehrwerte dann nur im Tooltip.
static func enge_hoehe(knoten: Node) -> bool:
	return hoehen_faktor(knoten) < 0.9


## Größte Figur, mit der Kopfzeile, Meldungen, Gegnerreihe und Befehle noch
## untereinander ins Bild passen. `unter`: Höhe von Schild und Status darunter.
static func figur_hoechstens(knoten: Node, unter: float) -> int:
	var hoehe := knoten.get_viewport().get_visible_rect().size.y
	# Rundenzeile, dazu Rand und Abstände der Spalte (enger: unterer_bereich).
	var rest := 24.0 + (64.0 if hoehe >= 720.0 else 28.0)
	var frei := hoehe - rest - ZUG_HOEHE - LOG_HOEHE - AKTIONEN_MIN_HOEHE - BefehlsFenster.RAND * 2.0 - unter
	return maxi(48, floori(frei / (1.0 + FIGUR_LUFT)))


## Meldungsfenster und unterer Bereich: Das Fenster mit den Kampf-Meldungen
## steht über der Arena (vor `arena` eingehängt, mittig), unten links die
## Gruppe, rechts das Befehlsfenster.
static func unterer_bereich(main: VBoxContainer, arena: Control) -> Dictionary:
	var hf := hoehen_faktor(main)
	if hf < 1.0:
		main.add_theme_constant_override("separation", 4)
		var rand := main.get_parent() as MarginContainer
		if rand != null:
			rand.add_theme_constant_override("margin_top", 6)
			rand.add_theme_constant_override("margin_bottom", 6)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	main.add_child(bottom)
	var links := VBoxContainer.new()
	links.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	links.add_theme_constant_override("separation", 8)
	links.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_child(links)
	var log_label := RichTextLabel.new()
	log_label.custom_minimum_size = Vector2(0, LOG_HOEHE)  # zwei Zeilen Text
	log_label.scroll_following = true
	log_label.add_theme_stylebox_override("normal", UiHolz.box_mit_rand("tafel", 10))
	log_label.add_theme_font_size_override("normal_font_size", 14)
	log_label.modulate.a = 0.0  # erst sichtbar mit der ersten Zeile (log_zeile)
	log_label.custom_minimum_size.x = LOG_BREITE
	var meldung := CenterContainer.new()
	meldung.add_child(log_label)
	main.add_child(meldung)
	main.move_child(meldung, arena.get_index())
	var party_row := HeldenReihe.new()
	party_row.add_theme_constant_override("separation", 10)
	links.add_child(party_row)
	# Befehle in einer Scroll-Spalte mit Höchsthöhe (Layout-Pass 2026-11): viele
	# Tränke oder Skill-Slots schieben weder die Spalte unter die Bildkante noch
	# Log und Party-Karten aus dem Bild; W/S scrollt den Fokus mit. Zu lange
	# Skill-/Itemnamen brechen um, statt die Spalte zu verbreitern.
	# Enge Zeilen: Die Höhe des Befehlsfensters bestimmt, wie viel Platz die
	# Gegner in der Arena darüber haben.
	var spalte := Bildschirm.HoehenListe.new(1, 0, aktionen_hoehe.bind(main, bottom))
	spalte.max_breite = AKTIONEN_MAX_BREITE
	var fenster := BefehlsFenster.rahmen(spalte)
	bottom.add_child(fenster)
	var action_box := spalte.liste
	action_box.set_meta(&"fenster", fenster)
	action_box.custom_minimum_size = Vector2(240, 0)
	party_row.befehle = fenster
	fenster.minimum_size_changed.connect(party_row.einpassen_bald)
	return {"log": log_label, "meldung": meldung, "party": party_row, "aktionen": action_box, "spalte": spalte}


## Gruppenreihe unten im Kampf. Ist es schmal (Oberfläche größer gestellt),
## rücken die Kugeln näher an die Figur, damit die Reihe neben das
## Befehlsfenster passt; ist es niedrig, werden die Plätze flacher
## (figur_faktor). Die Figur richtet sich nach der Höhe ihres Platzes, nicht
## nach der Breite.
class HeldenReihe:
	extends HBoxContainer
	const PLATZ_MIN := 36.0
	var befehle: Control

	func _init() -> void:
		child_entered_tree.connect(func(_kind: Node) -> void: einpassen_bald())
		child_exiting_tree.connect(func(_kind: Node) -> void: einpassen_bald())

	func _enter_tree() -> void:
		get_viewport().size_changed.connect(einpassen_bald)
		einpassen_bald()

	func _exit_tree() -> void:
		get_viewport().size_changed.disconnect(einpassen_bald)

	func einpassen_bald() -> void:
		einpassen.call_deferred()

	func einpassen() -> void:
		if not is_inside_tree() or befehle == null:
			return
		var karten := get_children().filter(func(k: Node) -> bool:
			return k.has_meta(&"platz") and not k.is_queued_for_deletion())
		var n := karten.size()
		if n == 0:
			return
		# 16 = Abstand zum Befehlsfenster (unterer_bereich).
		var frei := get_viewport_rect().size.x - KampfUi.KAMPF_RAND_X - 16.0 \
			- befehle.get_combined_minimum_size().x - get_theme_constant("separation") * (n - 1)
		var breite := clampf(floorf(frei / n) - 2.0 * Kugel.DURCHMESSER - 8.0, PLATZ_MIN, KampfUi.HELD_PLATZ.x)
		var hoehe := roundf(KampfUi.HELD_PLATZ.y * KampfUi.figur_faktor(self))
		for karte: Node in karten:
			var platz: Control = karte.get_meta(&"platz")
			if is_instance_valid(platz):
				platz.custom_minimum_size = Vector2(breite, hoehe)
				platz.pivot_offset = platz.custom_minimum_size * 0.5


## Das Befehlsfenster ploppt auf, wenn ein Menü hineinkommt (beim Räumen
## rufen, gefüllt wird danach). Es wächst aus seiner Ecke unten rechts und
## bleibt dabei schwach sichtbar, damit der Menüwechsel nicht blinkt. Zweimal
## vertagt: Erst muss die Spalte ihre Knöpfe einsortiert haben.
static func befehle_aufploppen(aktionen: Control) -> void:
	if not Bewegung.an(aktionen):
		return
	var zeigen := func() -> void:
		if not is_instance_valid(aktionen) or not aktionen.is_inside_tree():
			return
		for kind in aktionen.get_children():
			if not kind.is_queued_for_deletion():
				Bewegung.auf(aktionen.get_meta(&"fenster"), Bewegung.VON_TAFEL, Vector2.ONE, 0.35)
				return
	(func() -> void: zeigen.call_deferred()).call_deferred()


## Startfokus eines Befehlsmenüs (Host + Co-op-Gast): der erste vorhandene
## Knopf der Liste (gemerkte Wahl, erster nutzbarer Knopf, „Zurück“). Ohne ihn
## fängt das Fokus-Netz den ersten Tastendruck ab, und das Menü wirkt einen
## Druck lang tot.
static func start_fokus(kandidaten: Array) -> void:
	for knopf in kandidaten:
		if knopf != null:
			(knopf as Button).grab_focus.call_deferred()
			_fokus_ins_bild(knopf)
			return


## Die Befehlsspalte scrollt dem Fokus nach — bei einem eben erst eingehängten
## Knopf aber an die falsche Stelle: Bis zum Bildende stehen die Knöpfe des
## vorigen Menüs noch darüber. In langen Listen (viele Skills oder Tränke) lag
## der vorgewählte Knopf danach außerhalb der Spalte. Steht das neue Menü,
## rückt die Spalte nach: so weit oben wie möglich (Überschrift und Anfang
## der Liste bleiben zu sehen), der Knopf ganz im Bild.
static func _fokus_ins_bild(knopf: Button) -> void:
	var baum := Engine.get_main_loop() as SceneTree
	for i in 2:
		await baum.process_frame
	if not is_instance_valid(knopf) or not knopf.is_inside_tree() or not knopf.has_focus():
		return
	var knoten := knopf.get_parent()
	while knoten != null and not knoten is ScrollContainer:
		knoten = knoten.get_parent()
	var spalte := knoten as ScrollContainer
	if spalte == null:
		return
	# Unterkante des Knopfs im Inhalt der Spalte (ohne den Scrollstand).
	var unterkante := knopf.get_global_rect().end.y - spalte.get_global_rect().position.y + spalte.scroll_vertical
	spalte.scroll_vertical = maxi(0, ceili(unterkante - spalte.size.y))


## Der „Zurück“-Knopf des offenen Befehlsmenüs (Meta „zurueck“) — ihn löst die
## Abbrechen-Taste aus. Liegt ein Fenster darüber, das die Tastatur bei sich
## hält (UiTheme.fokus_einsperren, focus_mode NONE), gilt er als nicht
## erreichbar.
static func zurueck_knopf(aktionen: Control) -> Button:
	for kind in aktionen.get_children():
		var knopf := kind as Button
		if knopf != null and knopf.has_meta(&"zurueck") and not knopf.is_queued_for_deletion() \
				and not knopf.disabled and knopf.focus_mode != Control.FOCUS_NONE:
			return knopf
	return null


## Höchsthöhe der Befehlsspalte: was über dem unteren Bereich (Kopfzeile,
## Zugleiste, Gegnerreihe) mindestens gebraucht wird, bleibt frei — und nie
## höher als das volle Befehlsmenü (AKTIONEN_MAX_HOEHE), damit die Arena
## nicht zusammenschrumpft.
static func aktionen_hoehe(main: VBoxContainer, bottom: Control) -> float:
	var oben := main.get_combined_minimum_size().y - bottom.get_combined_minimum_size().y
	var frei := main.get_viewport_rect().size.y - KAMPF_RAND_Y - oben - BefehlsFenster.RAND * 2.0
	return clampf(frei, AKTIONEN_MIN_HOEHE, AKTIONEN_MAX_HOEHE)


## Gegnerreihe (Host + Gast): passt sich der Gegnerzahl an (Layout-Pass
## 2026-11). Bis zu 8 Gegner (Teilung, Riesenwuchs, Verstärkung) passen in
## die Bildbreite: erst rückt der Abstand zusammen (bis 4 px), dann werden
## die Panels schmaler (Namen brechen ohnehin um), notfalls auch die Plätze
## der 3D-Figuren. Wenige Gegner stehen unverändert. Panels melden ihren
## Figur-Platzhalter über die Meta &"figur_platz".
static func gegnerreihe(abstand: int) -> HBoxContainer:
	var reihe := HBoxContainer.new()
	reihe.add_theme_constant_override("separation", abstand)
	var einpassen := func(_kind: Node) -> void:
		gegnerreihe_einpassen.call_deferred(reihe, abstand)
	reihe.child_entered_tree.connect(einpassen)
	reihe.child_exiting_tree.connect(einpassen)
	return reihe


## Hängt ein Gegnerfeld in die Reihe (Host + Gast). Gewöhnlich stehen die Felder
## in der Reihenfolge ihres Erscheinens. Neben den Körpern eines großen Bosses
## (haupt) stehen die Begleiter links und rechts: an der festen Seite ihrer
## Gestalt (BossBau.GEFOLGE), sonst außen dort, wo weniger sind. Wer schon
## steht, behält seinen Platz. Die Boss-Körper kommen zuerst in die Reihe.
## seite: Platz beim Host (Netzfeld), 0 = selbst bestimmen. Das Feld merkt ihn
## sich als Meta &"seite" (0 = Mitte).
static func gegner_einreihen(reihe: HBoxContainer, panel: Control, gestalt: StringName, haupt: bool,
		seite := 0) -> void:
	reihe.add_child(panel)
	var mitte := -1  # Stelle des letzten Boss-Körpers
	var links := 0
	var rechts := 0
	for kind in reihe.get_children():
		if kind == panel or kind.is_queued_for_deletion() or not kind.has_meta(&"seite"):
			continue
		var platz := int(kind.get_meta(&"seite"))
		if platz == 0:
			mitte = kind.get_index()
		elif platz < 0:
			links += 1
		else:
			rechts += 1
	if haupt:
		panel.set_meta(&"seite", 0)
		if mitte >= 0:
			reihe.move_child(panel, mitte + 1)
	elif mitte >= 0:
		if seite == 0 and BossBau.GEFOLGE.has(gestalt):
			seite = int(BossBau.GEFOLGE[gestalt][1])
		if seite == 0:
			seite = -1 if links <= rechts else 1
		panel.set_meta(&"seite", signi(seite))
		if seite < 0:
			reihe.move_child(panel, 0)


## Links und rechts vom großen Boss stehen oft verschieden viele Begleiter: Die
## Reihe wird um die fehlende Breite größer (höchstens bis breite), so bleibt
## er in der Bildmitte.
static func _boss_mittig(reihe: HBoxContainer, panels: Array[Control], abstand: int, breite: float) -> void:
	var links := 0.0
	var mitte := 0.0
	var rechts := 0.0
	for panel in panels:
		var b := panel.get_combined_minimum_size().x + abstand
		var platz := int(panel.get_meta(&"seite", 1))
		if platz < 0:
			links += b
		elif platz == 0:
			mitte += b
		else:
			rechts += b
	reihe.alignment = BoxContainer.ALIGNMENT_BEGIN if links >= rechts else BoxContainer.ALIGNMENT_END
	reihe.custom_minimum_size.x = minf(breite, mitte - abstand + 2.0 * maxf(links, rechts))


static func gegnerreihe_einpassen(reihe_oder_frei: Variant, abstand_soll: int) -> void:
	# Untypisiert: beim Szenenwechsel kommt der Aufruf (deferred) erst nach
	# dem Freigeben der Reihe an.
	if not is_instance_valid(reihe_oder_frei) or not (reihe_oder_frei as Node).is_inside_tree():
		return
	var reihe := reihe_oder_frei as HBoxContainer
	var panels: Array[Control] = []
	for kind in reihe.get_children():
		if kind is Control and not kind.is_queued_for_deletion():
			panels.append(kind)
	var n := panels.size()
	if n == 0:
		return
	var breite := reihe.get_viewport_rect().size.x - KAMPF_RAND_X
	# Großer Boss mit Begleitern (gegner_einreihen)?
	var begleitet := panels.any(func(p: Control) -> bool: return int(p.get_meta(&"seite", 1)) == 0) \
		and panels.any(func(p: Control) -> bool: return int(p.get_meta(&"seite", 0)) != 0)
	var summe := 0.0
	var soll_je: Array[float] = []
	for panel in panels:
		if not panel.has_meta(&"soll_breite"):
			# Gast: der Rahmen ist so breit wie sein Inhalt (Figur-Platz).
			panel.set_meta(&"soll_breite", maxf(panel.custom_minimum_size.x,
				panel.get_combined_minimum_size().x))
		var soll_b := float(panel.get_meta(&"soll_breite"))
		if n >= FIGUR_BREITE_AB and panel.has_meta(&"boss_panel"):
			soll_b *= BOSS_PANEL_BREITE  # Boss bleibt bei vielen Gegnern der Größte
		if begleitet and int(panel.get_meta(&"seite", 1)) == 0:
			# Höheres Bild: Der Boss wird größer (KampfBuehne3D), seine Spalte auch.
			soll_b = maxf(soll_b, HAUPT_BREITE * clampf(reihe.get_viewport_rect().size.y / 720.0, 0.7, 1.4))
		soll_je.append(soll_b)
		summe += soll_b
	# Platz übrig: schmale Panels auf die Wunschbreite (flachere Schilder). Die
	# Figur-Plätze bleiben so groß wie vorgesehen.
	var summe_wunsch := 0.0
	for soll_b in soll_je:
		summe_wunsch += maxf(soll_b, SCHILD_WUNSCH)
	if n <= SCHILD_WUNSCH_BIS and summe_wunsch + abstand_soll * (n - 1) <= breite:
		for i in n:
			soll_je[i] = maxf(soll_je[i], SCHILD_WUNSCH)
		summe = summe_wunsch
	# Viele Begleiter, auf einer Seite mehr: Der freie Platz gegenüber zählt mit,
	# sonst stünde der Boss nicht in der Mitte (_boss_mittig).
	var luecken := n - 1
	if begleitet and n > SCHILD_WUNSCH_BIS:
		var neben := 0.0
		var mehr := 0
		for i in n:
			var platz := signi(int(panels[i].get_meta(&"seite", 1)))
			neben += soll_je[i] * platz
			mehr += platz
		summe += absf(neben)
		luecken += absi(mehr)
	var abstand := abstand_soll
	if n > 1 and summe + abstand_soll * luecken > breite:
		abstand = clampi(floori((breite - summe) / luecken), 4, abstand_soll)
	reihe.add_theme_constant_override("separation", abstand)
	var faktor := minf(1.0, (breite - abstand * luecken) / maxf(1.0, summe))
	var voll := begleitet and n >= FIGUR_BREITE_AB
	for i in n:
		var panel := panels[i]
		panel.custom_minimum_size.x = floorf(soll_je[i] * faktor)
		if panel.has_meta(&"werte"):
			var werte: Control = panel.get_meta(&"werte")
			werte.set_meta(&"platz", panel.custom_minimum_size.x - 2.0 * SCHILD_RAND)
			werte.set_meta(&"knapp", voll and enge_hoehe(reihe))
			_werte_umbrechen(werte)
		var platz: Variant = panel.get_meta(&"figur_platz", null)
		if is_instance_valid(platz) and platz is Control:
			var figur := platz as Control
			if not figur.has_meta(&"soll_groesse"):
				figur.set_meta(&"soll_groesse", figur.custom_minimum_size)
				figur.set_meta(&"soll_pivot", figur.pivot_offset)
			var soll: Vector2 = figur.get_meta(&"soll_groesse")
			var platz_b := panel.custom_minimum_size.x
			if voll and int(panel.get_meta(&"seite", 1)) != 0:
				platz_b *= BEGLEITER_PLATZ
			var f := minf(1.0, platz_b / maxf(1.0, soll.x))
			figur.custom_minimum_size = (soll * f).floor()
			figur.pivot_offset = (figur.get_meta(&"soll_pivot") as Vector2) * f
			figur.set_meta(&"max_breite", panel.custom_minimum_size.x + abstand)
	if begleitet:
		_boss_mittig(reihe, panels, abstand, breite)
	elif reihe.custom_minimum_size.x > 0.0:
		reihe.custom_minimum_size.x = 0.0  # die Begleiter sind weg


## Zeile ans Kampflog hängen; die leere Tafel bleibt bis dahin unsichtbar.
static func log_zeile(log_label: RichTextLabel, text: String) -> void:
	log_label.append_text(text + "\n")
	var erste := log_label.modulate.a == 0.0
	log_label.modulate.a = 1.0
	if erste:
		Bewegung.auf(log_label, Bewegung.VON_TAFEL)


## Held im Kampf: oben sein Platz in der Arena (`platz`, die 3D-Figur steht
## darauf) zwischen Lebens- und Mana-Kugel, darunter die Karte mit Name, Status
## und geplanter Aktion. "spalte" ist das Ganze (in die Gruppenreihe hängen und
## beim Entfernen freigeben), "root" die Karte (Rahmen, Abdunkeln, Tooltips).
static func party_karte(platz: Control, name: String, name_farbe := UiTheme.TEXT) -> Dictionary:
	var spalte := VBoxContainer.new()
	spalte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spalte.size_flags_vertical = Control.SIZE_SHRINK_END
	spalte.add_theme_constant_override("separation", 2)
	var oben := HBoxContainer.new()
	oben.alignment = BoxContainer.ALIGNMENT_CENTER
	oben.add_theme_constant_override("separation", 4)
	spalte.add_child(oben)
	var hp := Kugel.new(Stil3D.PAL["warnrot"].darkened(0.2), true)
	oben.add_child(hp)
	platz.custom_minimum_size = HELD_PLATZ
	platz.pivot_offset = HELD_PLATZ * 0.5
	platz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oben.add_child(platz)
	var mp := Kugel.new(MP_FARBE.darkened(0.2))
	oben.add_child(mp)

	spalte.set_meta(&"platz", platz)
	var panel := PanelContainer.new()
	spalte.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	panel.add_child(box)
	var name_label := Label.new()
	name_label.text = name
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 15)
	name_label.add_theme_color_override("font_color", name_farbe)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # gekürzt = „…“
	name_label.tooltip_text = name  # voller Name beim Darüberfahren
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(name_label)
	var status_label := Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	box.add_child(status_label)
	var plan_label := Label.new()
	plan_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plan_label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	plan_label.add_theme_color_override("font_color", UiTheme.GOLD)
	plan_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(plan_label)
	# Leere Zeilen brauchen keinen Platz (karte_zeilen).
	status_label.visible = false
	plan_label.visible = false
	# Zustand einer Boss-Regel („Im Rachen, 2 R.“): liegt über dem oberen
	# Kartenrand auf dem Platz der Figur, die Karte wächst dafür nicht. Er ragt
	# seitlich über die Karte hinaus: Bei großer Oberfläche ist sie schmaler als
	# der Text, und nur ein Held trägt einen Zustand.
	var schicht := Control.new()
	schicht.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var regel := _regel_zeile(UiTheme.SCHRIFT_NEBEN)
	regel.visible = false
	regel.add_theme_constant_override("outline_size", 5)
	regel.add_theme_color_override("font_outline_color", Color(UiTheme.KERBE, 0.95))
	regel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	regel.offset_left = -REGEL_UEBERHANG
	regel.offset_right = REGEL_UEBERHANG
	regel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	schicht.add_child(regel)
	schicht.item_rect_changed.connect(func() -> void:
		regel.offset_bottom = -schicht.position.y
		regel.offset_top = regel.offset_bottom - REGEL_HOEHE)
	panel.add_child(schicht)
	return {"root": panel, "spalte": spalte, "platz": platz, "hp": hp, "mp": mp,
		"status": status_label, "plan": plan_label, "name": name_label, "regel": regel}


## Status- und Plan-Zeile nur zeigen, wenn etwas darin steht.
static func karte_zeilen(karte: Dictionary) -> void:
	for schluessel in ["status", "plan"]:
		if karte.has(schluessel):
			var zeile: Label = karte[schluessel]
			zeile.visible = not zeile.text.is_empty()


## Zeile im Ergebnisfenster (Host + Koop-Gast): Gold-Bonus eines Blitzsiegs,
## schon im Gold-Betrag darüber enthalten.
static func blitzsieg_zeile(bonus: int, runde: int) -> Label:
	var zeile := Label.new()
	zeile.text = Loc.pick("Blitzsieg in Runde %d: +%d %% Gold (+%d)", "Swift victory in round %d: +%d%% gold (+%d)") \
		% [maxi(1, runde), roundi(Battle.BLITZSIEG_GOLD * 100), bonus]
	zeile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zeile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	zeile.add_theme_color_override("font_color", UiTheme.GOLD)
	return zeile


## Sieg-Fenster: Funde über dem Deckel (LootGenerator.funde_deckeln) sind Gold,
## das schon in der Gold-Zeile steckt.
static func ueberschuss_zeile(anzahl: int, gold: int) -> Label:
	var zeile := Label.new()
	zeile.text = Loc.pick("Weitere Funde: %s (+%d Gold, oben enthalten)",
		"Further finds: %s (+%d gold, included above)") \
		% [Loc.anzahl(anzahl, "Teil", "Teile", "item", "items"), gold]
	zeile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zeile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	zeile.add_theme_color_override("font_color", UiTheme.GOLD)
	return zeile


## Sieg-Fenster: eine Sammelzeile für alles, was der Auto-Verkauf genommen hat.
static func verkauft_zeile(anzahl: int, gold: int) -> Label:
	var zeile := Label.new()
	zeile.text = Loc.pick("Automatisch verkauft: %d Teile, +%d Gold",
		"Sold automatically: %d items, +%d gold") % [anzahl, gold]
	zeile.modulate = UiTheme.GOLD
	zeile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return zeile


## Sieg-Fenster: unter den Funden, wo man sie anlegt.
static func anlegen_zeile() -> Label:
	var zeile := Label.new()
	zeile.text = Loc.pick("Anlegen im Inventar (Taste %s)", "Equip in the inventory (key %s)") \
		% Settings.key_name(&"open_inventory")
	zeile.modulate = UiTheme.INFO
	zeile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return zeile


## Sieg-Fenster: Level-Aufstieg eines Helden, darunter alles, was er bringt.
## HP und MP füllt Combatant.gain_xp.
static func aufstieg_zeile(name: String, level: int, statuspunkte: int, skillpunkte: int, neue_slots := 0) -> Label:
	var teile: Array[String] = [Loc.pick("+%d Statuspunkte", "+%d stat points") % statuspunkte,
		Loc.pick("+%d Skillpunkte (Waffen-Training)", "+%d skill points (weapon training)") % skillpunkte]
	if neue_slots > 0:
		teile.append("+" + Loc.anzahl(neue_slots, "Skill-Slot", "Skill-Slots", "skill slot", "skill slots"))
	teile.append(Loc.pick("HP und MP voll", "HP and MP full"))
	var zeile := Label.new()
	zeile.text = Loc.pick("%s erreicht Level %d!", "%s reaches level %d!") % [name, level] + "\n" + " · ".join(teile)
	zeile.modulate = UiTheme.GUT
	zeile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return zeile


## Niederlage gegen einen Boss: Zahlen dieses Kampfs aus Battle.bilanz bzw. dem
## Netzfeld "bilanz". Aufladungen stehen nur da, wenn es welche gab: Der erste
## Boss lädt nie auf. null ohne Zahlen (kein Bosskampf).
static func bilanz_zeile(wert: Variant) -> Label:
	if not wert is Dictionary or (wert as Dictionary).is_empty():
		return null
	var daten: Dictionary = wert
	var zeile := Label.new()
	zeile.text = Loc.pick("Brüche: %d", "Breaks: %d") % zahl(daten.get("brueche"))
	var aufladungen := zahl(daten.get("aufladungen"))
	if aufladungen > 0:
		zeile.text += Loc.pick(" · Aufladungen: %d, davon verhindert: %d", " · Charge-ups: %d, prevented: %d") \
			% [aufladungen, zahl(daten.get("verhindert"))]
	zeile.modulate = UiTheme.INFO
	zeile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zeile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return zeile


## Sieg-Fenster: erster Sieg über einen großen Boss samt einmaliger Belohnung
## (GameState.erstsieg_texte), schon gutgeschrieben. Je Zeile [Label, Symbol,
## Material-ID]; ohne Erstsieg leer.
static func erstsieg_zeilen(erstsieg: Dictionary) -> Array:
	var zeilen: Array = []
	var texte: Array[String] = GameState.erstsieg_texte(erstsieg)
	var rune := StringName(String(erstsieg.get("rune", "")))
	for i in texte.size():
		var zeile := Label.new()
		zeile.text = texte[i]
		zeile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		zeile.add_theme_color_override("font_color", UiTheme.BELOHNUNG)
		if i == 0:
			zeile.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_KOPF)
			zeile.add_theme_color_override("font_color", leitfarbe(StringName(String(erstsieg.get("id", "")))))
		var mit_rune := i == 2 and rune != &""
		zeilen.append([zeile, &"gold" if i == 1 else &"", rune if mit_rune else &""])
	return zeilen


## Sieg-Fenster: Dieser Sieg hat eine Boss-Essenz eingebracht
## (GameState.essenzen_verdient).
static func essenz_zeile(id: StringName) -> Label:
	var zeile := Label.new()
	zeile.text = Loc.pick("Essenz: %s", "Essence: %s") % GrosseBosse.anzeige_name(id)
	zeile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zeile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	zeile.add_theme_color_override("font_color", UiTheme.BELOHNUNG)
	return zeile


## Meldung zum Kampfbeginn („Wolf ×2 und Golem erscheinen!“).
static func auftritt_meldung(namen: Array) -> String:
	if namen.is_empty():
		return ""
	var anzahl := {}
	for name: String in namen:
		anzahl[name] = int(anzahl.get(name, 0)) + 1
	var teile: Array[String] = []
	for name: String in anzahl:
		teile.append(name if anzahl[name] == 1 else "%s ×%d" % [name, anzahl[name]])
	var liste: String = teile[0]
	if teile.size() > 1:
		liste = ", ".join(teile.slice(0, -1)) + Loc.pick(" und ", " and ") + teile[-1]
	if namen.size() == 1:
		return Loc.pick("%s erscheint!", "%s appears!") % liste
	return Loc.pick("%s erscheinen!", "%s appear!") % liste


## Balken mit eigener Füllfarbe und mittiger Zahl („156/156"); HP-Balken
## (nach_fuellstand) wechseln unter 50 % zu Gold, unter 25 % zu Rot. Mit
## `rahmen` zieht sich ein Messingfaden um den ganzen Balken — auch der leere
## Teil bleibt vor dunklem Grund zu sehen (Gegner-Schilder).
static func balken(hoehe: int, farbe: Color, nach_fuellstand := false, mit_zahl := true,
		rahmen := false) -> ProgressBar:
	return Balken.new(hoehe, farbe, nach_fuellstand, mit_zahl, rahmen)


class Balken:
	extends ProgressBar

	var _zahl: Label
	var _fuellung: StyleBoxFlat
	var _nach_fuellstand: bool
	var _rahmen: StyleBoxFlat
	## Schild-HP (Status SHIELD): hellblaues Segment hinter den HP, bei
	## voller Leiste von rechts darübergelegt; Zahl „+N“.
	var schild := 0:
		set(wert):
			if wert == schild:
				return
			schild = maxi(0, wert)
			_neu(0.0)
			queue_redraw()

	func _init(hoehe: int, farbe: Color, nach_fuellstand: bool, mit_zahl: bool, rahmen := false) -> void:
		_nach_fuellstand = nach_fuellstand
		if rahmen:
			_rahmen = StyleBoxFlat.new()
			_rahmen.draw_center = false
			_rahmen.border_color = Color(UiTheme.MESSING, 0.85)
			_rahmen.set_border_width_all(1)
			_rahmen.set_corner_radius_all(4)
		show_percentage = false
		custom_minimum_size = Vector2(0, hoehe)
		var hintergrund := StyleBoxFlat.new()
		hintergrund.bg_color = Color(UiTheme.KERBE, 0.9)
		hintergrund.set_corner_radius_all(4)
		add_theme_stylebox_override("background", hintergrund)
		_fuellung = StyleBoxFlat.new()
		_fuellung.set_corner_radius_all(4)
		_fuellung.border_width_top = 2
		_faerben(farbe)
		add_theme_stylebox_override("fill", _fuellung)
		_zahl = Label.new()
		_zahl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_zahl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_zahl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		# Die Zeile ist höher als ein schmaler Balken: nach oben und unten
		# gleich überstehen lassen, sonst sitzt die Zahl unter der Mitte.
		_zahl.grow_vertical = Control.GROW_DIRECTION_BOTH
		_zahl.add_theme_font_size_override("font_size", maxi(UiTheme.SCHRIFT_MARKE, hoehe - 4))
		_zahl.add_theme_constant_override("outline_size", 3)
		_zahl.add_theme_color_override("font_outline_color", Color(UiTheme.KERBE, 0.8))
		_zahl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_zahl.visible = mit_zahl
		add_child(_zahl)
		value_changed.connect(_neu)
		changed.connect(_neu.bind(0.0))
		_neu(0.0)

	# Range meldet Wertänderungen nur im Baum — beim Einhängen nachziehen.
	func _ready() -> void:
		_neu(0.0)

	func _neu(_wert: float) -> void:
		_zahl.text = "%d/%d" % [roundi(value), roundi(max_value)]
		if schild > 0:
			_zahl.text += "  +%d" % schild
		queue_redraw()
		if _nach_fuellstand:
			var anteil := value / maxf(1.0, max_value)
			_faerben(HP_GUT if anteil > 0.5 else (HP_MITTEL if anteil > 0.25 else HP_KRITISCH))

	func _faerben(farbe: Color) -> void:
		_fuellung.bg_color = farbe
		_fuellung.border_color = farbe.lightened(0.3)

	func _draw() -> void:
		if _rahmen != null:
			draw_style_box(_rahmen, Rect2(Vector2.ZERO, size))
		if schild <= 0 or max_value <= 0.0:
			return
		var breite := size.x
		var anteil_hp := clampf(value / max_value, 0.0, 1.0)
		var anteil_schild := clampf(schild / max_value, 0.0, 1.0)
		var start := minf(anteil_hp, 1.0 - anteil_schild) * breite
		var rect := Rect2(start, 0, anteil_schild * breite, size.y)
		draw_rect(rect, Color(Stil3D.PAL["ui_schild"], 0.75))
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, 2)), Stil3D.PAL["stern"])

const SCHWACH_FARBE: Color = Stil3D.PAL["glut"]
const RESIST_FARBE: Color = Stil3D.PAL["ui_resist"]


## Bekannte Schwächen/Resistenzen eines Gegners: [[element, faktor], …] —
## nur, was die Spieler schon im Kampf entdeckt haben (GameState).
static func element_wissen(gegner: Combatant) -> Array:
	var liste: Array = []
	var schluessel := gegner.wissens_schluessel()
	for element in gegner.element_faktoren:
		if GameState.kennt_element(schluessel, int(element)):
			liste.append([int(element), float(gegner.element_faktoren[element])])
	return liste


## Füllt eine Chip-Reihe: ▲ Feuer (schwach, gold) · ▼ Eis (resistent, grau).
static func wissen_chips(box: HBoxContainer, liste: Array) -> void:
	for kind in box.get_children():
		kind.queue_free()
	for eintrag in liste:
		var block := BlockLibrary.element_block(int(eintrag[0]))
		if block == null:
			continue
		var schwach := float(eintrag[1]) > 1.0
		box.add_child(chip(("▲ " if schwach else "▼ ") + block.display_name,
			SCHWACH_FARBE if schwach else RESIST_FARBE))
	box.visible = not liste.is_empty()


## Kleiner farbiger Chip (Typen, Schwächen) — klick-durchlässig.
static func chip(text: String, farbe: Color) -> Control:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stil := StyleBoxFlat.new()
	stil.bg_color = Color(farbe.r, farbe.g, farbe.b, 0.22)
	stil.border_color = farbe
	stil.set_border_width_all(1)
	stil.set_corner_radius_all(4)
	stil.content_margin_left = 6
	stil.content_margin_right = 6
	stil.content_margin_top = 1
	stil.content_margin_bottom = 1
	panel.add_theme_stylebox_override("panel", stil)
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_MARKE)
	label.add_theme_color_override("font_color", farbe.lightened(0.35))
	panel.add_child(label)
	return panel


## Unsichtbarer Abstandhalter zwischen Figur-Platzhalter und Schild (FIGUR_LUFT).
static func figur_luft(groesse: float) -> Control:
	var luft := Control.new()
	luft.custom_minimum_size = Vector2(0, roundf(groesse * FIGUR_LUFT))
	luft.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return luft


## Standfestigkeit eines Bosses im Gegner-Schild (Host + Co-op-Gast): ein
## Kästchen je Punkt, darauf Wort und Zahl. Ist sie leer, sagt er „GEBROCHEN“;
## in der Taumel-Runde ist der ganze Balken golden und sagt „TAUMELT“, dazu den
## Schadensfaktor samt Kampfregel (Battle.taumel_faktor). Ohne
## Leiste (stand_max 0) unsichtbar.
class StandBalken:
	extends Control

	const HOEHE := 15
	const FUGE := 2.0

	var _stand := 0
	var _stand_max := 0
	var _taumelt := false
	var _text: Label

	func _init() -> void:
		custom_minimum_size = Vector2(0, HOEHE)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false
		_text = Label.new()
		_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_text.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_text.grow_vertical = Control.GROW_DIRECTION_BOTH
		_text.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_MARKE)
		_text.add_theme_color_override("font_outline_color", Color(UiTheme.KERBE, 0.95))
		_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_text)

	func setzen(stand: int, stand_max: int, taumelt: bool, faktor := Battle.TAUMEL_SCHADEN) -> void:
		_stand = stand
		_stand_max = stand_max
		_taumelt = taumelt
		visible = stand_max > 0
		if taumelt:
			_text.text = Loc.pick("TAUMELT · Schaden ×%s", "STAGGERED · damage ×%s") \
				% Loc.zahl(faktor, 2).rstrip("0").rstrip(",.")
		elif stand <= 0:
			_text.text = Loc.pick("GEBROCHEN · taumelt gleich", "BROKEN · staggers next")
		else:
			_text.text = Loc.pick("Standfestigkeit %d/%d", "Poise %d/%d") % [stand, stand_max]
		# Dunkle Schrift auf Gold braucht weder Kontur noch Schatten (der Schatten
		# des Themes ließ sie doppelt erscheinen).
		_text.add_theme_color_override("font_color", UiTheme.KERBE if taumelt else UiTheme.TEXT_HELL)
		_text.add_theme_constant_override("outline_size", 0 if taumelt else 4)
		if taumelt:
			_text.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		else:
			_text.remove_theme_color_override("font_shadow_color")
		queue_redraw()

	func _draw() -> void:
		if _stand_max <= 0:
			return
		if _taumelt:
			draw_rect(Rect2(Vector2.ZERO, size), UiTheme.GOLD)
			return
		var breite := (size.x - FUGE * (_stand_max - 1)) / _stand_max
		for i in _stand_max:
			var feld := Rect2(i * (breite + FUGE), 0, breite, size.y)
			draw_rect(feld, Color(UiTheme.KERBE, 0.9))
			if i < _stand:
				draw_rect(feld, (Stil3D.PAL["stern"] as Color).darkened(0.3))
			draw_rect(feld, UiTheme.MESSING, false, 1.0)


static func stand_zeigen(schild: Dictionary, stand: int, stand_max: int, taumelt: bool,
		faktor := Battle.TAUMEL_SCHADEN) -> void:
	(schild["stand"] as StandBalken).setzen(stand, stand_max, taumelt, faktor)


## Schadensfaktor im Taumeln aus dem Netzfeld "taumel_faktor"; fehlt er oder
## ist er Unsinn, gilt der übliche.
static func taumel_faktor_lesen(wert: Variant) -> float:
	var gueltig: bool = (wert is float or wert is int) and is_finite(float(wert)) and float(wert) > 0.0
	return float(wert) if gueltig else Battle.TAUMEL_SCHADEN


## Höhe der Zeile mit der Schadensvorschau, samt Zeilenabstand.
const VORSCHAU_HOEHE := 22

## Feld für die Schadensvorschau der Zielwahl an einem Gegner (Host + Co-op-
## Gast), mit dunkler Kontur wie der Status, damit es auch auf hellem
## Hallenboden lesbar bleibt. Es steht unter dem Schild: Die Tooltip-Tafel unter
## der Gegnerreihe verdeckt es nicht. `ueber`: in der Luft über dem Schild, wo die
## Spalte nicht höher werden darf. Bei Bossen macht sie schon die Standfestigkeit
## höher.
static func vorschau_feld(luft: Control, box: VBoxContainer, ueber: bool) -> Label:
	var feld := Label.new()
	feld.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feld.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # sonst schöbe ein langer Text die Tafel auf den Nachbarn
	feld.add_theme_constant_override("line_spacing", 0)  # drei Zeilen bleiben über den Kugeln der Helden
	feld.add_theme_font_size_override("font_size", 13)
	feld.add_theme_constant_override("outline_size", 5)
	feld.add_theme_color_override("font_outline_color", Color(UiTheme.KERBE, 0.9))
	feld.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ueber:
		feld.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		feld.grow_horizontal = Control.GROW_DIRECTION_BOTH
		feld.grow_vertical = Control.GROW_DIRECTION_BEGIN
		luft.add_child(feld)
	else:
		box.add_child(feld)
	return feld


## Vorschau an einem Gegner zeigen (battle_scene._estimate_action); {} = leeren.
static func vorschau_zeigen(panel: Dictionary, daten: Dictionary) -> void:
	var feld: Label = panel.get("preview")
	if feld == null:
		return
	feld.text = vorschau_text(daten) if not daten.is_empty() else ""
	feld.modulate = UiTheme.GUT if daten.get("effective", false) else UiTheme.BELOHNUNG


## „≈24 Schaden  +5 Brand !“ aus den Zahlen der Vorschau: "schaden", "teile"
## ([Art, Zahl] je Nebenwirkung) und "effective" (trifft eine Schwäche).
static func vorschau_text(daten: Dictionary) -> String:
	var teile: Array[String] = []
	if int(daten["schaden"]) > 0:
		teile.append(Loc.pick("≈%d Schaden", "≈%d damage") % int(daten["schaden"]))
	for teil: Array in daten["teile"]:
		match String(teil[0]):
			"brand":
				teile.append(Loc.pick("+%d Brand", "+%d burn") % int(teil[1]))
			"gift":
				teile.append(Loc.pick("+%d Gift", "+%d poison") % int(teil[1]))
			"einfrieren":
				teile.append(Loc.pick("Einfrieren ×%d", "freeze ×%d") % int(teil[1]))
			"durchnaesst":
				teile.append(Battle.status_display_name(Enums.Status.DURCHNAESST))
			"schlamm":
				teile.append(Loc.pick("Schlamm", "mud"))
	var text := "  ".join(teile)
	return text + " !" if daten["effective"] and not text.is_empty() else text


## Vorschau eines Ziels aus der Nachricht "vorschau" des Hosts. Art und Zahlen,
## den Text baut der Gast in seiner Sprache.
static func vorschau_lesen(wert: Variant) -> Dictionary:
	if not wert is Dictionary:
		return {}
	var daten: Dictionary = wert
	var teile: Array = []
	if daten.get("teile") is Array:
		for teil: Variant in daten["teile"]:
			if teil is Array and (teil as Array).size() == 2:
				teile.append([str(teil[0]), zahl(teil[1])])
	return {"schaden": zahl(daten.get("schaden")), "teile": teile, "effective": wahr(daten.get("effective"))}


## Zeile für den Zustand einer Boss-Regel. Zu lange Texte enden auf „…“,
## statt das Feld zu verbreitern.
static func _regel_zeile(schrift: int) -> Label:
	var zeile := Label.new()
	zeile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zeile.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	zeile.clip_text = true
	zeile.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	zeile.add_theme_font_size_override("font_size", schrift)
	zeile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return zeile


## Zustand der Boss-Regel an einem Kämpfer zeigen. `traeger`: Schild eines
## Gegners oder Karte eines Helden. Ohne Zustand wird die Zeile leer, behält
## aber ihren Platz.
static func regel_zeigen(traeger: Dictionary, daten: Dictionary) -> void:
	var zeile: Label = traeger.get("regel")
	if zeile == null:
		return
	zeile.text = GrosseBosse.anzeige_text(daten)
	if zeile.text.is_empty():
		return
	zeile.visible = true
	zeile.add_theme_color_override("font_color",
		UiTheme.ACHTUNG if wahr(daten.get("warnung")) else UiTheme.INFO)


## Was von einem Regelzustand zu zeigen ist: an Gefallenen nur, dass sie wieder
## aufstehen. Ein Zähler am toten Boss sähe sonst so aus, als käme er zurück.
static func regel_stand(daten: Dictionary, lebt: bool) -> Dictionary:
	return daten if lebt or str(daten.get("art", "")) == "zwilling" else {}


## Netz-Daten sind fremde Eingabe: JSON kennt nur Kommazahlen, Felder können
## fehlen oder einen anderen Typ haben.
static func zahl(wert: Variant) -> int:
	return int(wert) if wert is int or wert is float else 0


static func wahr(wert: Variant) -> bool:
	return wert is bool and wert


## Zustand aus Battle.regel_anzeige bzw. dem Netzfeld "regel": nur Art und
## Zahlen, der Text entsteht in der eigenen Sprache.
static func regel_lesen(wert: Variant) -> Dictionary:
	if not wert is Dictionary or (wert as Dictionary).is_empty():
		return {}
	var daten: Dictionary = wert
	return {"art": str(daten.get("art", "")), "wert": zahl(daten.get("wert")), "max": zahl(daten.get("max")),
		"runden": zahl(daten.get("runden")), "warnung": wahr(daten.get("warnung"))}


## Feld eines gefallenen Gegners dämpfen. Hat er noch einen Regelzustand
## („Steht auf in 1 R.“), bleibt dessen Zeile hell und nur der Rest verblasst.
static func gegner_daempfen(panel: Dictionary, lebt: bool) -> void:
	var schild: Dictionary = panel.get("schild", {})
	var regel: Label = schild.get("regel")
	var kehrt_zurueck := not lebt and regel != null and not regel.text.is_empty()
	(panel["root"] as Control).modulate = Color.WHITE if lebt or kehrt_zurueck else UiTheme.INAKTIV
	var rest := UiTheme.INAKTIV if kehrt_zurueck else Color.WHITE
	(panel["status"] as Control).modulate = rest
	for teil in ["name", "hp", "stand", "werte", "chips"]:
		if schild.has(teil):
			(schild[teil] as Control).modulate = rest


static func laedt_text() -> String:
	return Loc.pick("⚡ LÄDT AUF", "⚡ CHARGING")


## Abwehrwerte aus dem Netzfeld "abwehr" (battle_scene.abwehr_zahlen); {} =
## keine da.
static func abwehr_lesen(wert: Variant) -> Dictionary:
	if not wert is Dictionary or (wert as Dictionary).is_empty():
		return {}
	var daten: Dictionary = wert
	var arten: Array[int] = []
	if daten.get("arten") is Array:
		for art: Variant in daten["arten"]:
			if (art is int or art is float) and int(art) in Enums.PhysicalSubtype.values():
				arten.append(int(art))
	return {"hieb": zahl(daten.get("hieb")), "tief": zahl(daten.get("tief")), "hoch": zahl(daten.get("hoch")),
		"magie": zahl(daten.get("magie")), "arten": arten}


## Texte zu Abwehrwerten in Prozent: "ruestung", "magie" und "luecke", die
## Schadensart, die am besten durch die Rüstung geht (leer, wenn alle etwa
## gleich gut treffen).
static func abwehr_texte(zahlen: Dictionary) -> Dictionary:
	var ruestung := Loc.pick("Rüstung −%d %%", "Armor −%d%%") % int(zahlen["hieb"])
	var luecke := ""
	if int(zahlen["hoch"]) - int(zahlen["tief"]) >= 3:
		var gut: Array[String] = []
		for art: int in zahlen["arten"]:
			gut.append(Enums.physical_subtype_name(art))
		ruestung = Loc.pick("Rüstung −%d bis −%d %%", "Armor −%d to −%d%%") % [int(zahlen["tief"]), int(zahlen["hoch"])]
		luecke = "/".join(gut)
	return {"ruestung": ruestung, "magie": Loc.pick("Magie −%d %%", "Magic −%d%%") % int(zahlen["magie"]),
		"luecke": luecke}


## Dieselben Texte für den Tooltip: „Rüstung −4 bis −8 % (Stich ▲)“ und darunter
## „Magie −17 %“.
static func abwehr_tooltip(werte: Dictionary) -> String:
	var text: String = werte["ruestung"]
	if not String(werte["luecke"]).is_empty():
		text += " (%s ▲)" % werte["luecke"]
	return text + "\n" + String(werte["magie"])


## Schild unter einer Gegner-Figur (Host + Co-op-Gast): eine flache
## Rauchglas-Plakette mit Name, HP-Balken im Rahmen, bei Bossen der
## Standfestigkeit, dem Zustand einer Boss-Regel (regel_zeigen), einer
## Wertzeile (Rüstung, Magie) und einer Chip-Zeile (Lücke der Rüstung, Typen,
## entdeckte Schwächen).
## Vorher standen diese Zeilen klein und ohne Grund auf dem Hallenboden.
## `mit_regel`: Die Regelzeile hat von Anfang an ihren Platz (REGEL_HOEHE).
## Liefert {"root", "name", "hp", "stand", "regel", "werte", "ruestung",
## "magie", "chips", "luecke", "wissen"}; Wert- und Chip-Zeile brechen um, wenn
## der Platz bei vielen Gegnern eng wird.
static func gegner_schild(name: String, boss := false, mit_regel := false) -> Dictionary:
	var tafel := PanelContainer.new()
	var stil := UiTheme.glas_tafel()
	stil.content_margin_left = SCHILD_RAND
	stil.content_margin_right = SCHILD_RAND
	stil.content_margin_top = 1
	stil.content_margin_bottom = 3
	if boss:
		stil.border_color = Color(Stil3D.PAL["boss_siegel"], 0.85)
	tafel.add_theme_stylebox_override("panel", stil)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	tafel.add_child(box)
	var name_label := Label.new()
	name_label.text = name
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.add_theme_font_size_override("font_size", 13)
	name_label.add_theme_constant_override("line_spacing", -2)
	name_label.add_theme_color_override("font_color",
		(Stil3D.PAL["boss_siegel"] as Color).lerp(UiTheme.TEXT_HELL, 0.55) if boss else UiTheme.TEXT_HELL)
	box.add_child(name_label)
	var hp := balken(10, HP_GUT, true, false, true)
	box.add_child(hp)
	var stand := StandBalken.new()  # sichtbar erst mit stand_zeigen (Bosse)
	box.add_child(stand)
	var regel := _regel_zeile(UiTheme.SCHRIFT_MARKE)
	regel.custom_minimum_size = Vector2(0, REGEL_HOEHE - 2)
	regel.visible = mit_regel
	box.add_child(regel)
	var werte := HFlowContainer.new()
	werte.alignment = FlowContainer.ALIGNMENT_CENTER
	werte.add_theme_constant_override("h_separation", 8)
	werte.add_theme_constant_override("v_separation", 0)
	werte.visible = false  # erst mit Werten (schild_werte)
	box.add_child(werte)
	var zellen: Array[Label] = []
	for i in 2:
		var zelle := Label.new()
		zelle.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_MARKE)
		zelle.add_theme_color_override("font_color", UiTheme.TEXT)
		zelle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		werte.add_child(zelle)
		zellen.append(zelle)
	var chips := HFlowContainer.new()
	chips.alignment = FlowContainer.ALIGNMENT_CENTER
	chips.add_theme_constant_override("h_separation", 4)
	chips.add_theme_constant_override("v_separation", 2)
	chips.visible = false
	box.add_child(chips)
	var luecke := chip("", SCHWACH_FARBE)
	luecke.visible = false
	chips.add_child(luecke)
	var wissen := HBoxContainer.new()
	wissen.add_theme_constant_override("separation", 4)
	wissen.visible = false
	chips.add_child(wissen)
	return {"root": tafel, "name": name_label, "hp": hp, "stand": stand, "regel": regel, "werte": werte,
		"ruestung": zellen[0], "magie": zellen[1], "chips": chips, "luecke": luecke, "wissen": wissen}


## Wertzeile eines Gegner-Schilds setzen: Minderung durch Rüstung und Magie,
## dazu als Chip die Schadensart, die am besten durch die Rüstung geht (leer =
## keine Lücke).
static func schild_werte(schild: Dictionary, ruestung: String, magie: String, luecke: String) -> void:
	(schild["ruestung"] as Label).text = ruestung
	(schild["magie"] as Label).text = magie
	(schild["werte"] as Control).visible = true
	_werte_umbrechen(schild["werte"])
	var chip_luecke: Control = schild["luecke"]
	(chip_luecke.get_child(0) as Label).text = "▲ " + luecke
	chip_luecke.visible = not luecke.is_empty()
	schild_chips(schild)


## In einem schmalen Feld (viele Gegner, Meta &"platz" an der Wertzeile) bricht
## ein zu langer Wert um, sonst schöbe er die Tafel auf den Nachbarn. Fehlt bei
## niedrigem Bild auch die Höhe (Meta &"knapp"), steht er nur im Tooltip.
static func _werte_umbrechen(werte: Control) -> void:
	if bool(werte.get_meta(&"knapp", false)):
		werte.visible = false
	var platz := float(werte.get_meta(&"platz", INF))
	for zelle: Label in werte.get_children():
		var zu_lang := ceilf(zelle.get_theme_font(&"font").get_string_size(zelle.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			zelle.get_theme_font_size(&"font_size")).x) > platz
		zelle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if zu_lang else TextServer.AUTOWRAP_OFF
		zelle.custom_minimum_size.x = platz if zu_lang else 0.0
		if zu_lang:
			zelle.text = zelle.text.replace(" %", "\u00a0%")  # Zahl und Zeichen bleiben zusammen


## Die Chip-Zeile eines Gegner-Schilds zeigt sich nur, wenn sie etwas enthält
## (Typ-Chips der Szene, Lücke, entdeckte Schwächen) — sonst bliebe ein leerer
## Streifen. Nach jeder Änderung an den Chips aufrufen.
static func schild_chips(schild: Dictionary) -> void:
	var chips: Control = schild["chips"]
	var etwas := false
	for kind in chips.get_children():
		etwas = etwas or ((kind as Control).visible and not kind.is_queued_for_deletion())
	chips.visible = etwas


## Zugfolge-Leiste (Host + Co-op-Gast): Bildgröße der Felder und feste Höhe
## der Leiste — sie springt nicht mehr, wenn das Feld des Handelnden größer
## wird (Befehls- gegen Rundenphase).
const ZUG_BILD := 30
const ZUG_BILD_AKTIV := 40
const ZUG_HOEHE := ZUG_BILD_AKTIV + 12


## Ein Feld der Zugfolge-Leiste: dunkel hinterlegtes Porträt im Rahmen der
## Seite (Party/Gegner); wer gerade handelt, steht größer in einem kräftigen
## Goldrahmen mit Lichtsaum.
static func zug_feld(bild: Control, seite: Color, aktiv: bool) -> PanelContainer:
	var feld := PanelContainer.new()
	feld.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var stil := StyleBoxFlat.new()
	stil.bg_color = Color(UiTheme.KERBE, 0.72)
	stil.border_color = UiTheme.GOLD if aktiv else seite
	stil.set_border_width_all(3 if aktiv else 2)
	stil.set_corner_radius_all(5)
	stil.set_content_margin_all(3 if aktiv else 2)
	if aktiv:
		stil.shadow_color = Color(UiTheme.GOLD, 0.4)
		stil.shadow_size = 6
	feld.add_theme_stylebox_override("panel", stil)
	feld.add_child(bild)
	return feld


## Boss-Sieg (Host + Co-op-Gast): wartet, bis der Boss auf der Bühne
## zerfallen ist (KampfBuehne3D.boss_tod_rest) — erst dann zeigt die Szene ihr
## Ergebnisfenster. Grenze in Echtzeit: Steht die Boss-Figur nicht im Bild,
## läuft ihr Tod nie ab. Endet auch, wenn das Fenster inzwischen weg ist.
const BOSS_TOD_FRIST_MS := 4000


static func boss_tod_abwarten(buehne: KampfBuehne3D, fenster: Control) -> void:
	var baum := fenster.get_tree()
	var frist := Time.get_ticks_msec() + BOSS_TOD_FRIST_MS
	while is_instance_valid(fenster) and fenster.is_inside_tree() and is_instance_valid(buehne) \
			and buehne.boss_tod_rest() > 0.0 and Time.get_ticks_msec() < frist:
		await baum.process_frame


## Ergebnisfenster: Es liegt über Schadenszahlen und Bannern (z_index 41 bis 50)
## und wartet, bis der letzte Schlag gezeigt ist, danach noch LUFT Sekunden.
## LETZTER_SCHLAG: so lange dauert das etwa (Verzug der Klänge), FRIST: länger
## wartet es nie.
const BANNER_GRUPPE := &"kampf_banner"
const ERGEBNIS_EBENE := 60
const LETZTER_SCHLAG := 0.9
const LETZTER_SCHLAG_LUFT := 0.4
const LETZTER_SCHLAG_FRIST_MS := 4000


## Räumt stehende Banner weg (ihre Ränder schauten sonst neben dem
## Ergebnisfenster hervor).
static func banner_weg(eltern: Control) -> void:
	for knoten in eltern.get_children():
		if knoten.is_in_group(BANNER_GRUPPE):
			knoten.queue_free()


## Verzug des Banner-Klangs, wenn im selben Bild schon ein anderer Klang
## beginnt (Kampfbeginn).
const BANNER_KLANG_NACH := 0.3


## Großes, ausblendendes Banner in der Bildmitte (Erstschlag/Hinterhalt,
## Eigenheit entdeckt, Phase). `klang` erklingt mit dem Banner, `klang_nach`
## Sekunden später.
static func banner(eltern: Control, text: String, farbe: Color, klang := &"", klang_nach := 0.0) -> void:
	if klang != &"":
		if klang_nach > 0.0 and eltern.is_inside_tree():
			eltern.get_tree().create_timer(klang_nach).timeout.connect(Sfx.play.bind(klang))
		else:
			Sfx.play(klang)
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 46)
	label.add_theme_color_override("font_color", farbe)
	label.add_theme_constant_override("outline_size", 10)
	label.add_theme_color_override("font_outline_color", Color(UiTheme.KERBE, 0.9))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 50
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.add_to_group(BANNER_GRUPPE)
	eltern.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(1.4)
	tween.tween_property(label, "modulate:a", 0.0, 0.6)
	tween.tween_callback(label.queue_free)


## Boss-Phasenwechsel: Lichtblitz, die Halle färbt sich röter, Beben +
## Aufglühen des Bosses und ein Banner „Phase N“. Nennt nur die Phase,
## nicht was der Boss vorhat.
static func phasen_auftritt(eltern: Control, buehne: KampfBuehne3D, schluessel: Variant,
		phase: int) -> void:
	if buehne != null:
		buehne.boss_phase(schluessel, phase)
	banner(eltern, Loc.pick("Phase %d", "Phase %d") % phase, Stil3D.PAL["boss_siegel"])


## Boss-Banner als Letterbox: zwei dunkle Leisten schieben sich von oben und
## unten ins Bild — oben der Name, unten seine Eigenheiten — und gehen
## wieder. Das Boss-Panel und die Figur bleiben frei; Klicks gehen durch.
const LETTERBOX_HOEHE := 96.0
const BANNER_REIN := 0.35
const BANNER_STEHT := 2.4
const BANNER_RAUS := 0.45
## Auftritt eines großen Bosses: Er steht, bis ihn eine Taste oder ein Klick
## beendet. Nur wo niemand drückt, geht er von selbst: in Tests nach
## AUFTRITT_STEHT Sekunden Echtzeit, mit der KI-Brücke nach AUFTRITT_FRIST_MS.
const AUFTRITT_STEHT := 2.5
const AUFTRITT_FRIST_MS := 3500
## Mindestkontrast einer Leitfarbe auf den dunklen Leisten.
const KONTRAST_MIN := 4.5


## Leitfarbe eines großen Bosses als Schriftfarbe: so weit aufgehellt, dass sie
## auf den dunklen Leisten lesbar bleibt.
static func leitfarbe(id: StringName) -> Color:
	var farbe := Stil3D.farbe(GrosseBosse.farbe(id))
	for i in 12:
		if kontrast(farbe, UiTheme.KERBE) >= KONTRAST_MIN:
			break
		farbe = farbe.lightened(0.12)
	return farbe


## Kontrastverhältnis zweier Farben (WCAG, 1 bis 21).
static func kontrast(a: Color, b: Color) -> float:
	var hell_a := a.srgb_to_linear().get_luminance()
	var hell_b := b.srgb_to_linear().get_luminance()
	return (maxf(hell_a, hell_b) + 0.05) / (minf(hell_a, hell_b) + 0.05)


## Auftritt eines großen Bosses (Host + Co-op-Gast): Name, Titel und Regel in
## der eigenen Sprache. `bleibt`: Er steht, bis boss_banner_ende ihn abräumt.
static func grosser_auftritt(eltern: Control, id: StringName, buehne: KampfBuehne3D, bleibt := false) -> Control:
	return boss_banner(eltern, GrosseBosse.anzeige_name(id), GrosseBosse.regel_text(id), buehne,
		GrosseBosse.titel(id), leitfarbe(id), true, bleibt)


## Wartet, bis der Auftritt abgeräumt wurde. Die KI-Brücke drückt dafür keine
## Taste, mit ihr endet er nach der Frist.
static func auftritt_abwarten(ebene: Control) -> void:
	var baum := ebene.get_tree()
	# Erst wenn das Banner anläuft (_banner_ablauf): Das erste Bild einer neuen
	# Szene dauert und soll ihm keine Zeit nehmen.
	await baum.process_frame
	await baum.process_frame
	var bruecke := baum.root.get_node_or_null(^"KiBruecke")
	var mit_frist: bool = bruecke != null and bruecke.get(&"aktiv") == true
	var frist := Time.get_ticks_msec() + AUFTRITT_FRIST_MS
	while is_instance_valid(ebene) and not ebene.is_queued_for_deletion() and ebene.is_inside_tree() \
			and not (mit_frist and Time.get_ticks_msec() >= frist):
		await baum.process_frame


## Beendet diese Eingabe den Auftritt? Bestätigen, Abbrechen oder Klick,
## und nur ein frischer Druck: Eine schon gehaltene Taste schickt bloß Echos.
static func auftritt_abbruch(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var klick := event as InputEventMouseButton
		return klick.pressed and klick.button_index == MOUSE_BUTTON_LEFT
	return event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"ui_cancel")


## Banner sofort abräumen (Taste, Frist um, Kampf vorbei). Untypisiert:
## Es kann schon freigegeben sein.
static func boss_banner_ende(ebene: Variant, buehne: Variant) -> void:
	if is_instance_valid(ebene):
		var banner_ebene := ebene as Control
		if banner_ebene.has_meta(&"rahmen_tween"):
			var rahmen: Tween = banner_ebene.get_meta(&"rahmen_tween")
			if rahmen != null and rahmen.is_valid():
				rahmen.kill()
		banner_ebene.queue_free()
	if is_instance_valid(buehne):
		(buehne as KampfBuehne3D).rahmen_oben = 0.0


## buehne (optional): solange die obere Leiste steht, rahmt die Bühne den Boss
## darunter (KampfBuehne3D.rahmen_oben) — Krone, Hörner und Geweih bleiben frei.
## Große Bosse: `titel` steht unter dem Namen, `farbe` ersetzt das Boss-Rot,
## und mit `echtzeit` macht das Kampftempo das Banner nicht kürzer. Mit `bleibt`
## geht es nicht von selbst, unten steht dann die Taste dafür. Liefert die Ebene
## des Banners (auftritt_abwarten, boss_banner_ende).
static func boss_banner(eltern: Control, name: String, hinweis: String, buehne: KampfBuehne3D = null,
		titel := "", farbe: Color = Stil3D.PAL["boss_siegel"], echtzeit := false, bleibt := false) -> Control:
	var ebene := Control.new()
	ebene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ebene.z_index = 50
	ebene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	eltern.add_child(ebene)
	var leisten: Array[Control] = []
	for oben in [true, false]:
		var text := name if oben else hinweis
		var leiste := PanelContainer.new()
		leiste.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var stil := StyleBoxFlat.new()
		stil.bg_color = Color(UiTheme.KERBE, 0.94)
		stil.border_color = farbe if oben else UiTheme.GOLD
		stil.border_color.a = 0.75
		if oben:
			stil.border_width_bottom = 2
		else:
			stil.border_width_top = 2
		stil.content_margin_left = 24
		stil.content_margin_right = 24
		stil.content_margin_top = 10
		stil.content_margin_bottom = 10
		leiste.add_theme_stylebox_override("panel", stil)
		leiste.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if oben else Control.PRESET_BOTTOM_WIDE)
		leiste.custom_minimum_size = Vector2(0, LETTERBOX_HOEHE)
		leiste.grow_vertical = Control.GROW_DIRECTION_END if oben else Control.GROW_DIRECTION_BEGIN
		var label := _banner_label(text, 40 if oben else 18, farbe if oben else UiTheme.GOLD, 8 if oben else 6)
		if oben and not titel.is_empty():
			var kopf := VBoxContainer.new()
			kopf.alignment = BoxContainer.ALIGNMENT_CENTER
			kopf.add_theme_constant_override("separation", -4)
			kopf.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var titel_label := _banner_label(titel, UiTheme.SCHRIFT_KOPF, UiTheme.TEXT_HELL, 6)
			for zeile: Label in [label, titel_label]:
				zeile.autowrap_mode = TextServer.AUTOWRAP_OFF
				kopf.add_child(zeile)
			leiste.add_child(kopf)
		elif bleibt and not oben:
			var fuss := VBoxContainer.new()
			fuss.add_theme_constant_override("separation", 2)
			fuss.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.size_flags_vertical = Control.SIZE_EXPAND_FILL
			fuss.add_child(label)
			fuss.add_child(_banner_label(Loc.pick("[%s] Weiter", "[%s] Continue") % Settings.key_name(&"interact"),
				UiTheme.SCHRIFT_UNTER, UiTheme.TEXT_HELL, 4))
			leiste.add_child(fuss)
		else:
			leiste.add_child(label)
		ebene.add_child(leiste)
		leiste.visible = not text.is_empty()  # ohne Eigenheiten keine untere Leiste
		leisten.append(leiste)
	# Hineinschieben, sobald das Layout die Höhe kennt (_banner_ablauf).
	for leiste in leisten:
		leiste.modulate.a = 0.0
	if buehne != null:
		# Gleich ab dem ersten Bild gerahmt (die Figur erscheint nicht erst groß).
		buehne.rahmen_oben = eltern.get_global_rect().position.y + LETTERBOX_HOEHE
	_banner_ablauf(ebene, leisten, buehne, echtzeit, bleibt)
	return ebene


static func _banner_label(text: String, groesse: int, farbe: Color, kontur: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", groesse)
	label.add_theme_color_override("font_color", farbe)
	label.add_theme_constant_override("outline_size", kontur)
	label.add_theme_color_override("font_outline_color", Color(UiTheme.KERBE, 0.9))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _banner_ablauf(ebene: Control, leisten: Array[Control], buehne: KampfBuehne3D, echtzeit: bool,
		bleibt: bool) -> void:
	# Baum vorher merken: verlässt die Szene den Baum in diesen zwei Bildern
	# (Kampf sofort vorbei), wäre die Ebene beim zweiten Zugriff schon frei.
	var baum := ebene.get_tree()
	await baum.process_frame
	await baum.process_frame
	if not is_instance_valid(ebene) or not ebene.is_inside_tree() or ebene.is_queued_for_deletion():
		if is_instance_valid(buehne):
			buehne.rahmen_oben = 0.0
		return
	var steht := AUFTRITT_STEHT if echtzeit else BANNER_STEHT
	for i in leisten.size():
		var leiste := leisten[i]
		var ziel := leiste.position.y
		var weg := leiste.size.y * (-1.0 if i == 0 else 1.0)
		leiste.position.y = ziel + weg
		var t := leiste.create_tween().set_ignore_time_scale(echtzeit)
		t.tween_property(leiste, "position:y", ziel, BANNER_REIN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(leiste, "modulate:a", 1.0, 0.25)
		if i == 0 and is_instance_valid(buehne):
			buehne.rahmen_oben = leiste.get_global_rect().end.y - weg  # Endlage (steht noch oben draußen)
		if bleibt:
			continue
		t.tween_interval(steht)
		t.tween_property(leiste, "position:y", ziel + weg, BANNER_RAUS).set_trans(Tween.TRANS_CUBIC) \
			.set_ease(Tween.EASE_IN)
		t.parallel().tween_property(leiste, "modulate:a", 0.0, BANNER_RAUS)
		if i == 0 and is_instance_valid(buehne):
			# Mit der Leiste hinaus: der Boss richtet sich zu voller Größe auf.
			var r := buehne.create_tween().set_ignore_time_scale(echtzeit)
			r.tween_interval(BANNER_REIN + steht)
			r.tween_property(buehne, "rahmen_oben", 0.0, BANNER_RAUS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			ebene.set_meta(&"rahmen_tween", r)
	if bleibt:
		return
	var ende := ebene.create_tween().set_ignore_time_scale(echtzeit)
	ende.tween_interval(BANNER_REIN + steht + BANNER_RAUS + 0.1)
	ende.tween_callback(func() -> void: boss_banner_ende(ebene, buehne))


## Goldrahmen um die Karte des Helden, der gerade Befehle bekommt (UiHolz
## „tafel_aktiv“: helleres Holz, Glut-Rahmen statt Messing).
static func aktiv_setzen(karte: Control, aktiv: bool) -> void:
	if not aktiv:
		karte.remove_theme_stylebox_override("panel")
		return
	karte.add_theme_stylebox_override("panel", UiHolz.box("tafel_aktiv"))


## Tooltip von „Verteidigen“ (Host + Co-op-Gast), Regel: Battle.defend. Mit
## Wandel „Bedachtheit“ schützt die Haltung weniger, dessen Zeile folgt darunter.
static func verteidigen_tooltip(held: Combatant) -> String:
	var dauer := Loc.pick("vom eigenen Zug bis zum nächsten", "from the hero's own turn until the next one")
	var bedacht := Wandel.verteidigen_text(held)
	if bedacht.is_empty():
		return Loc.pick("Halbiert erlittenen Schaden, %s.", "Halves damage taken, %s.") % dauer
	return Loc.pick("Senkt erlittenen Schaden um %d %%, %s.", "Reduces damage taken by %d%%, %s.") \
		% [Wandel.BEDACHT_SCHUTZ, dauer] + "\n" + bedacht


## Knopf im Skill-Untermenü (Host + Co-op-Gast): Name und MP-Kosten, Sperr-
## Vermerk (ungültig / falsche Waffe), Tooltip mit Bausteinen und Wirkung.
## `mp`/`hp` = verfügbare MP/HP des Helden (beim Gast aus dem Netz-Stand;
## hp -1 = held.hp).
static func skill_knopf(skill: Skill, held: Combatant, mp: int, hp := -1) -> Button:
	var cost: int = skill.get_mp_cost(held)
	var richtwert := cost
	var wrong_weapon := not skill.usable_with_weapon(held)
	var grund := skill.fehler(held)
	var button := Button.new()
	button.text = "%s (%d MP)" % [skill.display_name, cost]
	var bezahlbar := mp >= cost
	if skill.hat(Enums.SkillModifier.VOLLHEILUNG):
		# Vollheilung: MP nach Bedarf (Richtwert = normale Kosten), notfalls alle.
		button.text = Loc.pick("%s (MP nach Bedarf)", "%s (MP as needed)") % skill.display_name
		bezahlbar = mp >= 1
	elif skill.hat(Enums.SkillModifier.BLUTPREIS):
		# Blutpreis kostet Leben statt Mana (Battle.use_skill) — gesperrt nur,
		# wenn die HP nicht reichen (er tötet nie selbst).
		var hp_kosten := maxi(1, roundi(cost * Battle.BLUTPREIS_FAKTOR))
		var leben := held.hp if hp < 0 else hp
		button.text = "%s (%d HP)" % [skill.display_name, hp_kosten]
		bezahlbar = leben > hp_kosten
	if not grund.is_empty():
		button.text += Loc.pick("  [ungültig]", "  [invalid]")
	elif wrong_weapon:
		button.text += Loc.pick("  [braucht %s]", "  [needs %s]") \
			% BlockLibrary.families_label(skill.required_weapon_families())
	button.disabled = not bezahlbar or wrong_weapon or not grund.is_empty()
	button.tooltip_text = grund if not grund.is_empty() else skill_tooltip(skill, richtwert)
	var wandel_text := Wandel.tooltip(held, skill)  # Wandel-Affixe, die auf diesen Skill wirken
	if grund.is_empty() and not wandel_text.is_empty():
		button.tooltip_text += "\n" + wandel_text
	return button


## Tooltip: woraus der Skill gebaut ist — direkt im Kampf nachschlagbar.
static func skill_tooltip(skill: Skill, cost: int) -> String:
	var parts: Array[String] = []
	for block in skill.blocks:
		if not block.display_name.is_empty():
			parts.append(block.display_name)
	var text := Loc.pick("Bausteine: %s\nKosten: %d MP", "Blocks: %s\nCost: %d MP") % [" + ".join(parts), cost]
	for effect in skill.get_effect_blocks():
		text += "\n· " + Battle.status_effect_text(effect.status, effect.potency)
	if skill.has_technique():
		text += "\n" + Loc.pick("Waffentechnik — nur mit: %s", "Weapon technique — only with: %s") \
			% BlockLibrary.families_label(skill.required_weapon_families())
	return text


static func punkte_text(member: Combatant) -> String:
	return Loc.pick("Punkte verteilen: %s (%d frei)", "Spend points: %s (%d free)") \
		% [member.display_name, member.stat_points]


## Knopf im Sieg-Panel (Host + Co-op-Gast): klappt die Punkteverteilung für
## diesen Helden auf — die Übersicht `box` weicht solange, „Fertig“ führt
## zurück. `speichern` = false, wenn der Stand gerade nicht gesichert werden
## darf (Host nach dem Boss: sonst stünde „Boss besiegt“ ohne Belohnungskarte
## im Stand).
static func punkte_knopf(panel: PanelContainer, box: VBoxContainer,
		member: Combatant, speichern := true) -> Button:
	var button := Button.new()
	button.text = punkte_text(member)
	# Verteilt die KI-Brücke von außen, frischt sie den Text über die Gruppe auf.
	button.set_meta(&"held", member)
	button.add_to_group(&"punkte_knopf")
	button.pressed.connect(func() -> void:
		button.release_focus()
		box.visible = false
		var wrap := VBoxContainer.new()
		wrap.add_theme_constant_override("separation", 10)
		var head := Label.new()
		head.text = Loc.pick("Statuspunkte — %s", "Stat points — %s") % member.display_name
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wrap.add_child(head)
		var alloc := StatAllocator.create(member)
		alloc.speichern = speichern
		wrap.add_child(alloc)
		var done := Button.new()
		done.text = Loc.pick("« Fertig", "« Done")
		done.pressed.connect(func() -> void:
			wrap.queue_free()
			button.text = punkte_text(member)
			button.disabled = member.stat_points <= 0
			box.visible = true
			# Tastatur-Fokus lag auf dem (gleich zerstörten) Fertig-Knopf —
			# SYNCHRON freigeben und neu vergeben (deferred liefe zu früh:
			# der sterbende Knopf hält den Fokus bis zum Frame-Ende, der
			# Wächter in focus_first_button bräche dann ab » Fokus = null).
			done.release_focus()
			UiTheme.focus_first_button(box))
		# Nach BESTÄTIGEN den Fokus zum Fertig-Knopf schieben (der Bestätigen-
		# Knopf sperrt sich selbst — gesperrte Knöpfe halten keinen Fokus).
		alloc.changed.connect(func() -> void:
			done.grab_focus())
		wrap.add_child(done)
		panel.add_child(wrap)
		alloc.fokus_setzen()
		if member.stat_points <= 0:
			done.grab_focus.call_deferred())
	return button
