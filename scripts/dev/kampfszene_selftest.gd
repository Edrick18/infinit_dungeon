extends SceneTree
## Headless-Selbsttest für Kampfszene und 3D-Kampfbühne. Spieltest 11:
## ~62 000 Fehler in kampf_buehne_3d.gd — verlässt ein Gegner den Kampf
## mitten drin (Metallschleim entwischt, Dieb flieht, Beschwörung endet),
## muss seine Figur abgemeldet werden, und _process darf an einem schon
## freigegebenen Platzhalter nicht abbrechen. Dazu die strenge Zielprüfung
## für Pläne von außen (Koop-Gast, KI-Brücke). Außerdem die Tastatur-
## Bedienung der Befehlsphase: Startfokus in jedem Menü, Abbrechen-Taste,
## Zeiger-Gedächtnis je Held und die abkürzbare Lesepause der Runde.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/kampfszene_selftest.gd
##
## Bühne und Kampfszene greifen auf Autoloads zu: Sie werden erst nach dem
## ersten Bild per load() geladen (vorher kompilieren sie im -s-Modus nicht).
## Speichern ist während des Tests gesperrt (GameState.slot_gesperrt).

var failures := 0


func _initialize() -> void:
	await process_frame
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs == null:
		_ende()
		return
	# Nie den echten Spielstand schreiben: Speichern sperren, Wegwerf-Slot.
	gs.slot_gesperrt = true
	SaveManager.active_slot = 98
	var waechter := FehlerWaechter.anmelden()
	# Ohne Fenster ist das Bild sonst quadratisch (1280 × 1280).
	_fenster(FENSTER[0][1])
	# Die Prüfungen messen die ruhende Bühne; Auftritt und Hüpfen eigens.
	load("res://scripts/stil3d/kampf_leben.gd").set("bewegt", false)
	await _test_buehne_direkt()
	await _test_buehne_leben()
	await _test_buehne_gliederpuppe()
	await _test_buehne_boss_tod()
	_test_boss_saeule()
	await _test_kampfszene(gs)
	await _test_gast_niederlage()
	await _test_boss_bilanz(gs)
	await _test_frueher_boss(gs)
	await _test_hinweis_erster_kampf(gs)
	await _test_sonderregeln_menue(gs)
	await _test_kampfmenue(gs)
	await _test_helden_inventar_im_kampf(gs)
	await _test_kampfende_taste(gs)
	await _test_fokus_tafel(gs)
	await _test_gast_menue(gs)
	await _test_schild_und_zugleiste(gs)
	await _test_gast_boss_tod()
	await _test_gast_rolle_und_blitz()
	await _test_gast_funde()
	await _test_boss_sieg(gs)
	await _test_regelzeile(gs)
	await _test_wiederaufstehen(gs)
	await _test_rundenende_der_regel(gs)
	await _test_grosser_auftritt(gs)
	await _test_auftritt_passt()
	_test_lexikon_erstsieg(gs)
	await _test_gast_grosser_boss()
	await _test_vorschau_trifft(gs)
	await _test_vorschau_serie(gs)
	await _test_vorschau_letztes_ziel(gs)
	await _test_gast_vorschau(gs)
	await _test_taumel_faktor(gs)
	await _test_anzeigen_passen(gs)
	await _test_tooltip_passt(gs)
	await _test_boss_platz(gs)
	await _test_weberin_voll(gs)
	await _test_stand_leiste(gs)
	await _test_boss_im_bild(gs)
	await _test_boss_meldungen(gs)
	await _test_zweiter_zug(gs)
	await _test_effekt_beim_aufstehen(gs)
	await _test_gast_figuren(gs)
	await _test_gast_auftritt(gs)
	_test_erstsieg_zeilen(gs)
	await _test_sieg_mit_serie(gs)
	await _test_ahnin_teil(gs)
	await _test_blitzsieg_fenster(gs)
	await _test_aufstieg_passt(gs)
	await _test_statuszeichen(gs)
	failures += waechter.fehler_melden()
	_ende()


func _ende() -> void:
	if failures == 0:
		print("SELFTEST OK — alle Kampfszenen-Tests bestanden")
		quit(0)
	else:
		print("SELFTEST FEHLGESCHLAGEN — %d Fehler" % failures)
		quit(1)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok: " + label)
	else:
		failures += 1
		printerr("  FEHLER: " + label)


func _bilder(anzahl: int) -> void:
	for i in anzahl:
		await process_frame


## Fenster mit Kopfzone (Bildschirm.fenster_titel): Zeilenabstand der Seite
## unter jedem Titel. Die Kopfzone ragt in diesen Abstand, er muss der des
## Themes sein (UiTheme.FENSTER_ABSTAND).
func _kopf_abstaende(fenster: Node) -> Array[int]:
	var abstaende: Array[int] = []
	for knoten in fenster.find_children("*", "Label", true, false):
		var kopf := (knoten as Label).get_theme_stylebox("normal") as StyleBoxTexture
		if kopf != null and kopf.expand_margin_bottom > 0.0 and knoten.get_parent() is VBoxContainer:
			abstaende.append((knoten.get_parent() as VBoxContainer).get_theme_constant("separation"))
	return abstaende


## Bühne allein: Platzhalter A wird freigegeben, OHNE abzumelden.
func _test_buehne_direkt() -> void:
	print("Kampfbühne: freigegebener Platzhalter bricht _process nicht ab:")
	var buehne = load("res://scripts/stil3d/kampf_buehne_3d.gd").new()  # untypisiert: Skript erst zur Laufzeit
	root.add_child(buehne)
	buehne.aufbauen()
	# Vorwärmen: Effekt-Lichter und Boss-Spot leuchten kurz unmerklich (ein
	# Licht mit Energie 0 zählt beim Zeichnen nicht — sonst neue Shader-
	# Variante beim ersten Treffer), danach sind sie wieder aus.
	var pool: Array = buehne.effekte._lichter
	_check(pool.size() == KampfHalle.LICHT_BUDGET["effekte"] and pool.all(func(l: OmniLight3D) -> bool:
		return l.light_energy > 0.0), "Vorwärmen: Effekt-Lichter zählen beim Kampfstart")
	_check((buehne._halle["boss_spot"] as SpotLight3D).light_energy > 0.0, "Vorwärmen: Boss-Spot zählt beim Kampfstart")
	_check((buehne._halle["boss_rand"] as SpotLight3D).light_energy > 0.0, "Vorwärmen: Boss-Randlicht zählt beim Kampfstart")
	# Boss-Spot nur auf der Halle, Randlicht nur auf Figuren (Rest Paket 4:
	# der rote Spot färbte den Boss um).
	_check((buehne._halle["boss_spot"] as SpotLight3D).light_cull_mask == KampfHalle.HALLE_EBENE
		and (buehne._halle["boss_rand"] as SpotLight3D).light_cull_mask == KampfHalle.FIGUR_EBENE,
		"Boss-Spot trifft nur die Halle, Randlicht nur die Figuren")
	var ui := Control.new()
	ui.size = Vector2(1280, 720)
	root.add_child(ui)
	var plaetze: Array[Control] = []
	for i in 3:
		var platz := Control.new()
		platz.position = Vector2(300 + i * 250, 300)
		platz.size = Vector2(100, 100)
		ui.add_child(platz)
		plaetze.append(platz)
	# Treffer-Blitz: ein Material je Figur (nicht pro Treffer neu), Kontur-
	# Hüllen blitzen nicht mit, Overlays kommen danach zurück.
	var truhe := FigurenBau.truhe()
	buehne.anmelden(&"t", plaetze[2], truhe, func() -> bool: return true)
	var teile: Array = buehne._eintraege[&"t"]["teile"]
	_check(teile.size() == 1 and not Stil3D.ist_kontur((teile[0] as MeshInstance3D).material_override),
		"Blitz-Teile ohne Kontur-Hülle (%d)" % teile.size())
	buehne.blitz(&"t", false)
	var mat1: Variant = buehne._eintraege[&"t"]["blitz_mat"]
	buehne.blitz(&"t", true)
	_check(mat1 != null and mat1 == buehne._eintraege[&"t"]["blitz_mat"], "Blitz-Material wird wiederverwendet")
	_check((teile[0] as MeshInstance3D).material_overlay == mat1, "Blitz liegt als Overlay auf dem Körper")
	await _bilder(40)
	_check((teile[0] as MeshInstance3D).material_overlay == null, "nach dem Blitz ist das Overlay wieder weg")
	# Hit-Stop friert die Figur kurz ein, Squash staucht sie danach.
	buehne.trefferstopp(&"t")
	_check(float(buehne._eintraege[&"t"]["stopp"]) > 0.0, "Hit-Stop gesetzt")
	buehne.rueckstoss(&"t")
	_check(float(buehne._eintraege[&"t"]["quetsch"]) == 0.0, "Rückstoß startet den Squash")
	await create_timer(0.6).timeout
	# Konstante über die Skript-Tabelle: KampfEffekte direkt zu nennen, ließe
	# diesen Test im -s-Modus nicht kompilieren (Autoloads, s. oben).
	var reichweite: float = buehne.effekte.get_script().get_script_constant_map()["LICHT_REICHWEITE"]
	_check(pool.all(func(l: OmniLight3D) -> bool:
		return l.light_energy == 0.0 and is_equal_approx(l.omni_range, reichweite)),
		"nach dem Vorwärmen sind die Effekt-Lichter aus (normale Reichweite)")
	_check((buehne._halle["boss_spot"] as SpotLight3D).light_energy == 0.0, "nach dem Vorwärmen ist der Boss-Spot aus")
	_check((buehne._halle["boss_rand"] as SpotLight3D).light_energy == 0.0, "nach dem Vorwärmen ist das Randlicht aus")
	_check((teile[0] as MeshInstance3D).layers == KampfHalle.FIGUR_EBENE, "Figurteile liegen auf der Figuren-Ebene")
	# Langer Hit-Stop nur bei echtem Krit/Volltreffer — „Schwachstelle“ kommt
	# auch als art krit, ist aber keiner (kurzer Stopp wie jeder Treffer).
	buehne._eintraege[&"t"]["stopp"] = 0.0
	var ort := {"welt": KampfHalle.MITTE, "schluessel": &"t"}
	buehne.effekte._einschlag({"art": &"krit", "schwach": true}, ort)
	var kurz := float(buehne.HIT_STOP_KURZ)
	_check(float(buehne._eintraege[&"t"]["stopp"]) <= kurz, "Schwachstelle löst keinen langen Hit-Stop aus")
	buehne.effekte._einschlag({"art": &"krit", "voll": true}, ort)
	_check(float(buehne._eintraege[&"t"]["stopp"]) > kurz, "Volltreffer löst den langen Hit-Stop aus")
	buehne.abmelden(&"t")
	buehne.anmelden(&"a", plaetze[0], Node3D.new(), func() -> bool: return true)
	buehne.anmelden(&"b", plaetze[1], Node3D.new(), func() -> bool: return true)
	plaetze[0].free()  # wie das queue_free des Panels ohne abmelden
	buehne._process(0.016)
	_check(not buehne.hat(&"a"), "Eintrag mit freigegebenem Platzhalter wird abgemeldet")
	var fig_b: Node3D = buehne._eintraege[&"b"]["fig"]
	_check(fig_b.visible, "spätere Figur wird weiter positioniert und gezeigt")
	# Danach angemeldete Figur erscheint ebenfalls (vorher blieb sie unsichtbar).
	buehne.anmelden(&"c", plaetze[2], Node3D.new(), func() -> bool: return true)
	buehne._process(0.016)
	var fig_c: Node3D = buehne._eintraege[&"c"]["fig"]
	_check(fig_c.visible, "neu angemeldete Figur wird sichtbar")
	# Auch eine schon freigegebene Figur darf abmelden() nicht stören.
	fig_b.free()
	buehne._process(0.016)
	_check(not buehne.hat(&"b"), "Eintrag mit freigegebener Figur wird abgemeldet")
	buehne.queue_free()
	ui.queue_free()
	await _bilder(2)


## Lebendige Monster: Auftritt (erst nicht da, dann gelandet), Held im
## Rücken zum Bild, Blinzeln mit Lidern, kein Lid auf hohlen Augen.
func _test_buehne_leben() -> void:
	print("Lebendige Monster (Auftritt, Heldenblick, Lider):")
	var leben: GDScript = load("res://scripts/stil3d/kampf_leben.gd")
	leben.set("bewegt", true)
	var buehne = load("res://scripts/stil3d/kampf_buehne_3d.gd").new()
	root.add_child(buehne)
	buehne.aufbauen()
	var ui := Control.new()
	ui.size = Vector2(1280, 720)
	root.add_child(ui)
	var plaetze: Array[Control] = []
	for i in 3:
		var platz := Control.new()
		platz.position = Vector2(300 + i * 260, 300)
		platz.size = Vector2(128, 128)
		ui.add_child(platz)
		plaetze.append(platz)
	await _bilder(2)
	buehne.anmelden(&"erster", plaetze[0], FigurenBau.fuer_archetyp(&"troll"), func() -> bool: return true)
	buehne.anmelden(&"zweiter", plaetze[1], FigurenBau.fuer_archetyp(&"troll"), func() -> bool: return true)
	var held_figur := FigurenBau.held_mit(Color.WHITE)
	held_figur.set_meta(&"held", true)
	buehne.anmelden(&"held", plaetze[2], held_figur, func() -> bool: return true)
	buehne._process(0.01)
	var erster: Node3D = buehne._eintraege[&"erster"]["fig"]
	var zweiter: Node3D = buehne._eintraege[&"zweiter"]["fig"]
	var oben := erster.position.y
	_check(oben > 0.5 and not zweiter.visible and held_figur.visible,
		"Auftritt: der erste Gegner fällt herein, der zweite folgt, der Held steht schon (Höhe %.1f)" % oben)
	for i in 80:
		buehne._process(0.03)
		buehne._eintraege[&"erster"]["huepf_in"] = 100.0
	_check(zweiter.visible and erster.position.y < 0.3, "nach dem Auftritt stehen alle am Boden")
	var blick: Vector3 = held_figur.global_basis.z
	_check(blick.z < -0.5 and erster.global_basis.z.z > 0.5,
		"Held mit dem Rücken zum Bild, Gegner blicken nach vorn")
	var eintrag: Dictionary = buehne._eintraege[&"erster"]
	eintrag["blink_in"] = 0.01
	buehne._process(0.03)
	var lider: Array = eintrag["lider"] if eintrag["lider"] != null else []
	_check(lider.size() == 2 and (lider[0] as Node3D).visible, "Blinzeln: zwei Lider zu")
	buehne._process(0.3)
	_check(not (lider[0] as Node3D).visible, "danach wieder offen")
	# Schädel haben hohle Augen und bekommen keine Lider.
	var schaedel := FigurenBau.fuer_archetyp(&"skelett")
	buehne.anmelden(&"schaedel", plaetze[0], schaedel, func() -> bool: return true)
	var knochen: Dictionary = buehne._eintraege[&"schaedel"]
	knochen["blink_in"] = 0.01
	buehne._process(0.03)
	var hohl: Array = (schaedel.get_meta(&"augen", []) as Array).filter(func(a: Array) -> bool: return a[4])
	_check(hohl.size() == 2 and (knochen["lider"] as Array).is_empty(), "hohle Augen blinzeln nicht")
	# Ein gefallener Gegner bleibt stehen, bis der tödliche Treffer gezeigt ist
	# und zerplatzen() ihn holt: erst schwillt er an, dann ist er weg.
	var lebt_noch := {"da": false}
	buehne.anmelden(&"opfer", plaetze[1], FigurenBau.fuer_archetyp(&"wolf"), func() -> bool: return lebt_noch["da"])
	var opfer: Dictionary = buehne._eintraege[&"opfer"]
	opfer["auftritt"] = 5.0
	for i in 10:
		buehne._process(0.05)
	_check((opfer["fig"] as Node3D).visible and float(opfer["tot"]) == 0.0,
		"gefallen, aber noch nicht zerplatzt: die Figur steht noch")
	var teile_vorher: int = buehne.effekte.get_child_count()
	buehne.zerplatzen(&"opfer")
	buehne._process(0.1)
	_check((opfer["fig"] as Node3D).visible, "sie schwillt noch an")
	buehne._process(0.2)
	_check(not (opfer["fig"] as Node3D).visible, "dann ist sie weg")
	await create_timer(0.35).timeout
	_check(buehne.effekte.get_child_count() > teile_vorher, "und die Brocken fliegen")
	leben.set("bewegt", false)
	buehne.queue_free()
	ui.queue_free()
	await _bilder(2)


## Gliederpuppe auf der Bühne (Figuren 2.0): Treffer-Blitz auf ALLEN Gliedern
## und dem Schmuck, danach kommt das Strahlend-Overlay zurück; Bodenschmuck
## bleibt beim Wippen/Quetschen am Arena-Boden; Treffer und Phasenwechsel
## starten ihre Posen, Schleime quetschen/wippen.
func _test_buehne_gliederpuppe() -> void:
	print("Kampfbühne mit Gliederpuppe (Blitz, Overlay, Bodenschmuck, Posen):")
	var buehne = load("res://scripts/stil3d/kampf_buehne_3d.gd").new()
	root.add_child(buehne)
	buehne.aufbauen()
	var ui := Control.new()
	ui.size = Vector2(1280, 720)
	root.add_child(ui)
	var platz := Control.new()
	platz.position = Vector2(560, 260)
	platz.size = Vector2(140, 140)
	ui.add_child(platz)
	var figur := FigurenBau.schmuecken(FigurenBau.fuer_archetyp(&"koenigschleim",
		{"boss": true, "massstab": FigurenBau.KAMPF_BOSS_MASSSTAB}), "elite", false, "strahlend", true)
	buehne.anmelden(&"g", platz, figur, func() -> bool: return true)
	var e: Dictionary = buehne._eintraege[&"g"]
	var teile: Array = e["teile"]
	var in_gliedern := 0
	var glieder: Dictionary = figur.get_meta("glieder")
	for mi in teile:
		if (mi as Node).get_parent() != figur and (mi as Node).get_parent() in glieder.values():
			in_gliedern += 1
	_check(in_gliedern >= 2 and teile.all(func(mi: MeshInstance3D) -> bool:
		return not Stil3D.ist_kontur(mi.material_override)), "Blitz-Teile: Rumpf und Glieder, keine Hüllen (%d in Gliedern)"
		% in_gliedern)
	var strahl: Material = (teile[0] as MeshInstance3D).material_overlay
	_check(strahl != null, "Strahlend-Overlay liegt vor dem Treffer auf dem Körper")
	buehne.blitz(&"g", false)
	var blitz_mat: Variant = e["blitz_mat"]
	_check(teile.all(func(mi: MeshInstance3D) -> bool: return mi.material_overlay == blitz_mat),
		"Blitz liegt auf allen Körperteilen (auch Gliedern und Schmuck)")
	await create_timer(0.6).timeout
	var vorher: Array = e["overlay"]
	var zurueck := true
	for i in teile.size():
		zurueck = zurueck and (teile[i] as MeshInstance3D).material_overlay == vorher[i]
	_check(zurueck and (teile[0] as MeshInstance3D).material_overlay == strahl,
		"nach dem Blitz kehren die Overlays zurück (Strahlend-Glanz auf dem Körper)")
	# Bodenschmuck (Elite-Ring, Boss-Siegel) bleibt am Boden, egal wie die
	# Figur wippt, quetscht oder hüpft.
	var abweichung := 0.0
	var skalen: Array[float] = []
	for i in 12:
		await process_frame
		skalen.append(figur.scale.y)
		for teil in figur.get_meta("boden_teile", []):
			abweichung = maxf(abweichung, absf((teil as Node3D).global_position.y - 0.015))
	_check(abweichung < 0.02, "Bodenschmuck bleibt am Arena-Boden (Abweichung %.3f)" % abweichung)
	_check(skalen.max() - skalen.min() > 0.0005, "Schleim quetscht/wippt (Skala ändert sich)")
	# Boss-Auftritt (Rest Paket 4): solange die Letterbox steht, bleibt der
	# Scheitel samt Krone unter ihrer Unterkante; danach wieder volle Größe.
	var kam: Camera3D = buehne._kamera
	var fuss_y := platz.get_global_rect().end.y
	var scheitel_px := func() -> float:
		var oben := float(e["hoehe"]) * figur.scale.y + float(figur.get_meta("schwebt", 0.0)) * figur.scale.y
		return kam.unproject_position(Vector3(figur.global_position.x, oben, figur.global_position.z)).y
	await process_frame
	var frei_skala := figur.scale.y
	var frei_oben: float = scheitel_px.call()
	buehne.rahmen_oben = frei_oben + 40.0  # Leiste reicht 40 px in die Figur
	var tiefst := -INF
	for i in 6:
		await process_frame
		tiefst = maxf(tiefst, -float(scheitel_px.call()))
	_check(-tiefst >= buehne.rahmen_oben + 4.0 and figur.scale.y < frei_skala,
		"Letterbox: Boss gerahmt (Scheitel %.0f px unter der Leiste %.0f px)" % [-tiefst, buehne.rahmen_oben])
	_check(-tiefst < fuss_y, "gerahmter Boss steht weiter auf seinem Platz")
	buehne.rahmen_oben = 0.0
	await process_frame
	await process_frame
	_check(absf(figur.scale.y - frei_skala) < frei_skala * 0.1, "ohne Letterbox wieder volle Größe")
	buehne.rueckstoss(&"g")
	buehne.boss_phase(&"g", 2)
	await _bilder(3)
	_check(float(e["treffer_t"]) > 0.0 and float(e["phase_t"]) > 0.0, "Treffer- und Phasen-Pose laufen")
	buehne.queue_free()
	ui.queue_free()
	await _bilder(2)


## Boss-Lichtsäule: Kern und Mantel bleiben unterhalb des Boss-Scheitels
## ganz aus (sonst additiver Schleier VOR der Figur in der Schrägsicht).
## Boss-Tod auf der Bühne: eigene Inszenierung statt des schnellen Verpuffens.
## Der Boss steht noch (der tödliche Treffer schlägt erst ein), wankt und
## zerfällt dann langsam — ein gewöhnlicher Gegner ist da längst weg. Der
## Kamerastoß beachtet den Schalter Bildschirm-Wackeln. Dazu die beiden
## Bodenzeichen: Kontaktschatten unter jeder Figur, Ring unter dem Ziel.
func _test_buehne_boss_tod() -> void:
	print("Kampfbühne: Kontaktschatten, Zielring, Boss-Tod:")
	var einstellungen: Node = root.get_node(^"Settings")
	var wackeln_vorher: bool = einstellungen.bildschirm_wackeln
	var buehne = load("res://scripts/stil3d/kampf_buehne_3d.gd").new()
	root.add_child(buehne)
	buehne.aufbauen()
	var ui := Control.new()
	ui.size = Vector2(1280, 720)
	root.add_child(ui)
	var plaetze: Array[Control] = []
	for i in 2:
		var platz := Control.new()
		platz.position = Vector2(400 + i * 300, 300)
		platz.size = Vector2(100, 100)
		ui.add_child(platz)
		plaetze.append(platz)
	var lebt := {"boss": true, "wolf": true}
	buehne.anmelden(&"boss", plaetze[0], FigurenBau.truhe(), func() -> bool: return lebt["boss"])
	buehne.anmelden(&"wolf", plaetze[1], FigurenBau.truhe(), func() -> bool: return lebt["wolf"])
	buehne._process(0.016)
	var boss_fig: Node3D = buehne._eintraege[&"boss"]["fig"]
	var wolf_fig: Node3D = buehne._eintraege[&"wolf"]["fig"]
	var schatten: MeshInstance3D = buehne._eintraege[&"boss"]["schatten"]
	_check(boss_fig.visible and schatten.visible and absf(schatten.position.x - boss_fig.position.x) < 0.01
		and absf(schatten.position.z - boss_fig.position.z) < 0.01 and schatten.position.y < 0.2 and schatten.scale.x > 0.2,
		"Kontaktschatten liegt am Boden unter der Figur (Breite %.2f)" % schatten.scale.x)
	var ring: MeshInstance3D = buehne._zielring
	_check(not ring.visible, "ohne Zielwahl kein Zielring")
	buehne.ziel_markieren(&"wolf")
	buehne._process(0.016)
	_check(ring.visible and absf(ring.position.x - wolf_fig.position.x) < 0.01
		and ring.scale.x <= float(buehne.ZIELRING_MAX) + 0.001, "Zielring liegt unter dem gewählten Ziel")
	buehne.ziel_markieren(&"boss", "gold")
	buehne._process(0.016)
	_check(ring.visible and absf(ring.position.x - boss_fig.position.x) < 0.01, "der Ring wandert mit der Wahl")
	buehne.ziel_markieren(null)
	_check(not ring.visible, "Zielwahl vorbei: der Ring ist weg")

	_check(not buehne.stirbt_als_boss(&"boss") and buehne.boss_tod_rest() == 0.0,
		"ohne Boss-Auftritt stirbt niemand als Boss")
	buehne.boss_intro(&"boss")
	_check(buehne.stirbt_als_boss(&"boss") and not buehne.stirbt_als_boss(&"wolf") and buehne.boss_tod_rest() == 0.0,
		"nach dem Auftritt: nur der Boss, und solange er lebt, wartet nichts")
	var gesamt: float = float(buehne.BOSS_TOD_VORLAUF) + float(buehne.BOSS_TOD_WANKEN) + float(buehne.BOSS_TOD_ZERFALL)
	# Ohne Bildschirm-Wackeln: kein Kamerastoß (der Auftritt hat davor einen gesetzt).
	einstellungen.bildschirm_wackeln = false
	buehne._stoss = 0.0
	lebt["boss"] = false
	lebt["wolf"] = false
	_check(is_equal_approx(buehne.boss_tod_rest(), gesamt), "der Boss fällt: %.2f s bis zum Ergebnis" % gesamt)
	var effekte_vorher: int = buehne.effekte.get_child_count()
	for i in 10:
		buehne._process(0.05)  # 0,5 s
	_check(float(buehne._eintraege[&"wolf"]["tot"]) == 1.0 and not wolf_fig.visible,
		"ein gewöhnlicher Gegner ist nach 0,5 s verpufft")
	_check(float(buehne._eintraege[&"boss"]["tot"]) == 0.0 and boss_fig.visible
		and float(buehne._eintraege[&"boss"]["abgang"]) > 0.0,
		"der Boss steht nach 0,5 s noch (er wankt, statt zu verpuffen)")
	_check(buehne.effekte.get_child_count() > effekte_vorher and buehne._boss_phase == 0,
		"Boss-Tod spielt eigene Effekte, die Halle verlässt die Boss-Stimmung (%d neue Effektteile)"
		% (buehne.effekte.get_child_count() - effekte_vorher))
	_check(buehne._stoss == 0.0, "Bildschirm-Wackeln aus: kein Kamerastoß")
	_check(buehne.boss_tod_rest() > 0.0 and buehne.boss_tod_rest() < gesamt, "das Ergebnis wartet noch (%.2f s)" % buehne.boss_tod_rest())
	for i in 20:
		buehne._process(0.05)  # bis 1,5 s: mitten im Zerfall
	var mitten := float(buehne._eintraege[&"boss"]["tot"])
	_check(mitten > 0.0 and mitten < 1.0 and boss_fig.visible, "nach 1,5 s zerfällt er (%.0f %%)" % (mitten * 100.0))
	for i in 12:
		buehne._process(0.05)
	_check(float(buehne._eintraege[&"boss"]["tot"]) == 1.0 and not boss_fig.visible and buehne.boss_tod_rest() == 0.0
		and not (buehne._eintraege[&"boss"]["schatten"] as Node3D).visible,
		"nach %.2f s ist der Boss zerfallen, das Ergebnis darf kommen" % gesamt)
	# Mit Bildschirm-Wackeln stößt die Kamera (zweiter Boss).
	einstellungen.bildschirm_wackeln = true
	lebt["boss"] = true
	buehne._process(0.016)
	_check(not buehne._eintraege[&"boss"].has("abgang"), "lebt der Boss wieder (neuer Kampf), beginnt sein Tod von vorn")
	buehne._stoss = 0.0
	lebt["boss"] = false
	for i in 8:
		buehne._process(0.05)
	_check(buehne._stoss > 0.0, "Bildschirm-Wackeln an: der Boss-Tod stößt die Kamera")
	einstellungen.bildschirm_wackeln = wackeln_vorher
	buehne.abmelden(&"boss")
	_check(not is_instance_valid(schatten) or schatten.is_queued_for_deletion(), "abgemeldet: der Schatten geht mit der Figur")
	buehne.queue_free()
	ui.queue_free()
	await _bilder(2)


func _test_boss_saeule() -> void:
	print("Boss-Lichtsäule (Dungeon):")
	var welt = load("res://scripts/dungeon/dungeon_welt_3d.gd").new()
	var boss := FigurenBau.fuer_archetyp(&"demonenkonig", {"boss": true, "massstab": 1.5})
	var scheitel := FigurenBau.umriss_lokal(boss).end.y
	welt._boss_saeule(boss)
	var saeulen := 0
	var frei := true
	for teil in boss.get_meta("saeule", []):
		var mi := teil as MeshInstance3D
		if mi == null or not (mi.mesh is CylinderMesh):
			continue
		saeulen += 1
		var mat := mi.material_override as ShaderMaterial
		var beginn := float(mat.get_shader_parameter("beginn")) * float(mat.get_shader_parameter("hoehe"))
		frei = frei and beginn >= scheitel
	_check(saeulen == 2 and frei, "Kern und Mantel beginnen über dem Scheitel (%.2f)" % scheitel)
	_check(boss.get_meta("saeule_weit", false), "Boss-Säule auf der ganzen Ebene sichtbar")
	# Säulenfuß (Rest Paket 4): reicht bis zum Boden, steht aber HINTER dem
	# Boss — von der Kamera weg und außerhalb seines Umrisses.
	var fuss: MeshInstance3D = boss.get_meta("saeule_fuss", null)
	var box := FigurenBau.umriss_lokal(boss)
	var halb := minf(maxf(maxf(absf(box.position.x), box.end.x), maxf(absf(box.position.z), box.end.z)),
		0.42 * float(boss.get_meta("groesse", 1.0)))
	var weg := fuss.position * Vector3(1, 0, 1) if fuss != null else Vector3.ZERO
	var richtung: Vector3 = welt.get_script().get_script_constant_map()["KAMERA_RICHTUNG"]
	var zur_kamera := Vector3(richtung.x, 0, richtung.z).normalized()
	var fuss_beginn: Variant = (fuss.material_override as ShaderMaterial).get_shader_parameter("beginn") if fuss != null 		else 1.0
	_check(fuss != null and (fuss_beginn == null or is_zero_approx(float(fuss_beginn)))
		and weg.normalized().dot(zur_kamera) < -0.99 and weg.length() > halb and weg.length() < 1.6,
		"Säulenfuß vom Boden an, dicht hinter dem Boss (%.2f > Rumpf %.2f)" % [weg.length(), halb])
	boss.free()
	welt.free()


## Dauerzeichen der Zustände an den Figuren (STIL-3D.md 7f): Jeder Zustand aus
## Enums.Status hat ein Zeichen oder steht begründet in der Ausnahmeliste; die
## Zeichen werden nur bei Änderung gebaut, die Kopfreihe steht über dem
## Scheitel, bleibt unter der Zugleiste und kommt beim Koop-Gast aus dem
## Netz-Stand. Dazu die vorher stummen Befehle (Verteidigen, Banner-Klang) und
## der Schalter Bildschirm-Wackeln für Helden-Karten und Gegner-Platzhalter.
func _test_statuszeichen(gs: Node) -> void:
	print("Kampfbühne: Dauerzeichen für jeden Zustand:")
	var skript = load("res://scripts/stil3d/kampf_buehne_3d.gd")  # untypisiert: Skript erst zur Laufzeit
	var farben: Dictionary = load("res://scripts/stil3d/kampf_effekte.gd").get_script_constant_map()["STATUS_FARBEN"]
	var kopf: Array = skript.KOPF_ZEICHEN
	var namen: Array = Enums.Status.keys()
	var ausnahmen: Array = []
	for id in skript.OHNE_ZEICHEN:
		ausnahmen.append(int(id))
	var offen: Array = []
	for id: int in Enums.Status.values():
		if bool(skript.hat_zeichen(id)) == (id in ausnahmen):
			offen.append(namen[id])
	_check(offen.is_empty(), "jeder Zustand hat ein Zeichen oder steht in der Ausnahmeliste (offen: %s)" % str(offen))
	# Durchnässt: eigenes Kopfzeichen (Tropfen über Wellenlinie), nicht das
	# der Blutung (ein Tropfen) oder der Erschöpfung (zwei Tropfen).
	var nass_zeichen: Array = skript.zeichen_teile(Enums.Status.DURCHNAESST)
	var nass_formen: Array = nass_zeichen.map(func(teil: Array) -> StringName: return teil[0])
	_check(int(Enums.Status.DURCHNAESST) in kopf and farben.has(int(Enums.Status.DURCHNAESST))
		and nass_formen.has(&"dreieck") and nass_formen.count(&"box") == 4
		and nass_zeichen != skript.zeichen_teile(Enums.Status.BLEED)
		and nass_zeichen != skript.zeichen_teile(Enums.Status.EXHAUSTED)
		and nass_zeichen != skript.zeichen_teile(Enums.Status.MANA_REGEN),
		"„Durchnässt“ hat ein eigenes Kopfzeichen in seiner Farbe: Tropfen über Wellenlinie (%d Teile)" % nass_zeichen.size())
	# Ohne Zeichen bleiben nur die Schein-Status, die beim Anwenden sofort
	# wirken und nie an einer Figur hängen (Enums.Status: „Kein echter Status“,
	# dazu der Lebensraub).
	var schein: Array = [int(Enums.Status.LIFESTEAL), int(Enums.Status.CLEANSE), int(Enums.Status.REVIVE),
		int(Enums.Status.ENTZAUBERN), int(Enums.Status.LEBENSGABE), int(Enums.Status.INNERE_RUHE),
		int(Enums.Status.MANARAUB)]
	ausnahmen.sort()
	schein.sort()
	_check(ausnahmen == schein, "ohne Zeichen: nur die sieben Schein-Status (%d)" % ausnahmen.size())
	var leer: Array = []
	var gleich: Array = []
	for i in kopf.size():
		var teile: Array = skript.zeichen_teile(kopf[i])
		if teile.is_empty() or not farben.has(kopf[i]):
			leer.append(namen[kopf[i]])
		for k in range(i + 1, kopf.size()):
			if teile == skript.zeichen_teile(kopf[k]):
				gleich.append("%s=%s" % [namen[kopf[i]], namen[kopf[k]]])
	_check(leer.is_empty() and gleich.is_empty(),
		"jedes der %d Kopfzeichen hat eine eigene Form und eine Statusfarbe (ohne: %s, gleich: %s)"
		% [kopf.size(), str(leer), str(gleich)])
	var mesh: ArrayMesh = skript.zeichen_mesh(Enums.Status.WEAKEN)
	_check(mesh == skript.zeichen_mesh(Enums.Status.WEAKEN) and mesh.get_surface_count() == 1
		and mesh.get_faces().size() > 0, "ein Mesh je Kopfzeichen, einmal gebaut (eine Fläche)")
	var dreiecke := 0
	for id in kopf:
		@warning_ignore("integer_division")
		dreiecke = maxi(dreiecke, (skript.zeichen_mesh(id) as ArrayMesh).get_faces().size() / 3)
	_check(dreiecke > 0 and dreiecke <= 1000, "ein Kopfzeichen hat höchstens 1000 Dreiecke (größtes: %d)" % dreiecke)

	var buehne = skript.new()
	root.add_child(buehne)
	buehne.aufbauen()
	var ui := Control.new()
	ui.size = Vector2(1280, 720)
	root.add_child(ui)
	var platz := Control.new()
	platz.position = Vector2(560, 300)
	platz.size = Vector2(120, 120)
	ui.add_child(platz)
	buehne.anmelden(&"z", platz, FigurenBau.truhe(), func() -> bool: return true)
	buehne._process(0.016)
	var e: Dictionary = buehne._eintraege[&"z"]
	_check(e["kopfreihe"] == null and (e["status"] as Dictionary).is_empty(), "ohne Zustand trägt die Figur kein Zeichen")
	buehne.status_setzen(&"z", [Enums.Status.WEAKEN, Enums.Status.BURN, Enums.Status.CLEANSE])
	var reihe: Node3D = e["kopfreihe"]
	var kinder: Array = reihe.get_children()
	_check(str(e["kopf"]) == str([int(Enums.Status.BURN), int(Enums.Status.WEAKEN)])
		and (e["status"] as Dictionary).keys() == [int(Enums.Status.BURN)],
		"Geschwächt + Brand + Reinigen: Kopfzeichen in fester Reihenfolge, Flammen am Körper, Reinigen ohne (%s)" % str(e["kopf"]))
	var brand: Node = e["status"][int(Enums.Status.BURN)]
	var figur_teile: Array = (e["fig"] as Node).get_children()
	buehne.status_setzen(&"z", [Enums.Status.BURN, Enums.Status.WEAKEN])
	buehne.status_setzen(&"z", [Enums.Status.WEAKEN, Enums.Status.BURN, Enums.Status.REVIVE])
	_check(reihe.get_children() == kinder and e["kopfreihe"] == reihe and e["status"][int(Enums.Status.BURN)] == brand
		and (e["fig"] as Node).get_children() == figur_teile,
		"gleiche Zustände erneut gesetzt: kein Zeichen wird neu gebaut")
	_check((kinder[0] as MeshInstance3D).mesh == skript.zeichen_mesh(Enums.Status.BURN)
		and (kinder[0] as MeshInstance3D).material_override == (kinder[1] as MeshInstance3D).material_override,
		"Kopfzeichen teilen sich Mesh (je Zustand) und Material")
	buehne.status_setzen(&"z", [Enums.Status.BURN, Enums.Status.SLOW])
	var danach: Array = reihe.get_children()
	_check(danach.size() == 2 and danach.has(kinder[0]) and not danach.has(kinder[1])
		and str(e["kopf"]) == str([int(Enums.Status.BURN), int(Enums.Status.SLOW)]),
		"Änderung: das bleibende Zeichen behält seinen Knoten, nur das neue wird gebaut")

	# Lage und Größe im Bild.
	buehne._process(0.016)
	var kam: Camera3D = buehne._kamera
	var figur: Node3D = e["fig"]
	var skala := figur.scale.y / (e["basis"] as Vector3).y
	var scheitel := kam.unproject_position(figur.position + Vector3(0, float(e["hoehe"]) * skala, 0))
	var unten := kam.unproject_position(reihe.global_position)
	var px := func() -> float:
		return kam.unproject_position(reihe.global_transform * Vector3(1, 0, 0)).distance_to(
			kam.unproject_position(reihe.global_position))
	var teilung := float(skript.KOPF_TEILUNG)
	_check(reihe.visible and unten.y <= scheitel.y and scheitel.y - unten.y < 30.0 and absf(unten.x - scheitel.x) < 2.0,
		"die Kopfreihe steht dicht über dem Scheitel (%.0f px darüber)" % (scheitel.y - unten.y))
	var gross: float = px.call()
	_check(absf(gross - float(skript.KOPF_PX)) < 1.0, "wenige Zeichen: volle Größe (%.1f px)" % gross)
	var sieben: Array = [Enums.Status.BURN, Enums.Status.POISON_DOT, Enums.Status.BLEED, Enums.Status.SCHWEIGEN,
		Enums.Status.MARKED, Enums.Status.CURSED, Enums.Status.WEAKEN]
	buehne.status_setzen(&"z", sieben)
	buehne._process(0.016)
	var klein: float = px.call()
	var zeilen := func() -> int:
		var hoehen := {}
		for kind: Node3D in reihe.get_children():
			hoehen[snappedf(kind.position.y, 0.01)] = true
		return hoehen.size()
	_check(reihe.get_child_count() == 7 and zeilen.call() == 1 and klein < gross
		and klein >= float(skript.KOPF_PX_MIN) and 7.0 * klein * teilung <= platz.size.x + float(skript.KOPF_ZUGABE),
		"sieben Zeichen: eine Reihe, kleiner, so breit wie der Platz der Figur (%.1f px)" % klein)
	buehne.status_setzen(&"z", sieben + [Enums.Status.ARMOR_BREAK, Enums.Status.SLOW])
	_check(reihe.get_child_count() == 9 and zeilen.call() == 2, "neun Zeichen: zwei Reihen")
	# Zugleiste: Ein Feld direkt über der Figur drängt die Reihe nach unten, ein
	# Feld daneben nicht.
	var leiste := Control.new()
	leiste.size = Vector2(1280, 20)
	ui.add_child(leiste)
	var feld := Control.new()
	feld.position = Vector2(500, 0)
	feld.size = Vector2(240, scheitel.y + 6.0)
	leiste.add_child(feld)
	buehne.deckel = leiste
	buehne.status_setzen(&"z", [Enums.Status.BURN])
	buehne._process(0.016)
	unten = kam.unproject_position(reihe.global_position)
	_check(unten.y - float(px.call()) * teilung >= feld.get_global_rect().end.y,
		"unter einem Feld der Zugleiste weicht die Reihe nach unten aus (Oberkante %.0f, Feld bis %.0f)"
		% [unten.y - float(px.call()) * teilung, feld.get_global_rect().end.y])
	feld.position.x = 900.0
	buehne._process(0.016)
	_check(kam.unproject_position(reihe.global_position).y <= scheitel.y, "ein Feld daneben stört nicht")
	buehne.deckel = null

	print("Schalter Bildschirm-Wackeln: Helden-Karten und Gegner-Platzhalter:")
	var einstellungen: Node = root.get_node(^"Settings")
	var wackeln_vorher: bool = einstellungen.bildschirm_wackeln
	var ausschlag := func(knoten: Array) -> float:
		var groesster := 0.0
		var ende := Time.get_ticks_msec() + 90
		while Time.get_ticks_msec() < ende:
			await process_frame
			for k: Control in knoten:
				groesster = maxf(groesster, absf(k.rotation))
		return groesster
	var karte := Control.new()
	karte.size = Vector2(200, 100)
	ui.add_child(karte)
	einstellungen.bildschirm_wackeln = false
	buehne.effekte._karte_wackeln(karte)
	var karte_aus: float = await ausschlag.call([karte])
	einstellungen.bildschirm_wackeln = true
	buehne.effekte._karte_wackeln(karte)
	var karte_an: float = await ausschlag.call([karte])
	_check(karte_aus == 0.0 and karte_an > 0.0,
		"Helden-Karte schüttelt nur mit Bildschirm-Wackeln (aus %.3f, an %.3f)" % [karte_aus, karte_an])
	buehne.status_setzen(&"z", [])
	buehne._process(0.016)
	_check(not reihe.visible and reihe.get_child_count() == 0, "ohne Zustand ist die Kopfreihe leer und unsichtbar")
	buehne.abmelden(&"z")
	_check(reihe.is_queued_for_deletion(), "abgemeldet: die Kopfreihe geht mit der Figur")
	buehne.queue_free()
	ui.queue_free()
	await _bilder(2)

	print("Kampfszene: Banner-Klang, Verteidigen, Wackeln der Platzhalter:")
	var sfx: Node = root.get_node(^"Sfx")
	var kui = load("res://scripts/ui/kampf_ui.gd")  # untypisiert: Skript erst zur Laufzeit
	var party: Array[Combatant] = TestContent.make_party()
	_auffrischen(party)
	gs.party = party
	gs.current_run = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var gegner: Array[Combatant] = []
	for i in 2:
		gegner.append(EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 1, rng))
	gs.pending_battle = {"enemy_id": -1, "is_boss": false, "enemies": gegner, "ueberraschung": Battle.ERSTSCHLAG}
	sfx._zuletzt.erase(&"bestaetigen")
	var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
	root.add_child(szene)
	await process_frame
	_check(not sfx._zuletzt.has(&"bestaetigen"), "Erstschlag: der Banner-Klang lässt dem Kampfbeginn den Vortritt")
	await create_timer(float(kui.BANNER_KLANG_NACH) + 0.3).timeout
	_check(sfx._zuletzt.has(&"bestaetigen"), "Erstschlag: das Banner erklingt (heller Zweiklang)")
	sfx._zuletzt.erase(&"hinterhalt")
	kui.banner(szene, "Test", Color.WHITE, &"hinterhalt")
	_check(sfx.hat(&"hinterhalt") and sfx._zuletzt.has(&"hinterhalt"), "Banner mit Klang: der dumpfe Schlag spielt mit dem Banner")
	var wissen_vorher: Array = gs.eigenheit_wissen.duplicate()
	gs.eigenheit_wissen.erase(String(gegner[0].archetype_id))
	sfx._zuletzt.erase(&"seltener_fund")
	szene._on_eigenheit(gegner[0], &"flatterhaft")
	_check(sfx._zuletzt.has(&"seltener_fund"), "Eigenheit entdeckt: Banner mit Entdeckungs-Ton")
	# Aufheben ist eine Entdeckung, zählt aber nicht für den Auftrag „Eigenheit
	# auslösen“ (das Auslösen am zweiten Wolf zählt).
	var auftraege_vorher: Array = gs.merchant_orders.duplicate()
	var auftrag := {"type": "eigenheit", "eigenheit": &"rudel", "count": 3, "progress": 0,
		"reward": {"kind": "gold", "gold": 1}}
	gs.merchant_orders.assign([auftrag])
	gs.eigenheit_wissen.erase(String(gegner[0].archetype_id))
	szene.battle._eigenheit_konter(party[0], gegner[0], [&"feuer"] as Array[StringName])
	_check(gs.kennt_eigenheit(String(gegner[0].archetype_id)) and gegner[0].eigenheit == &""
		and int(auftrag["progress"]) == 0, "Aufheben: entdeckt, aber nicht für den Auftrag gezählt")
	szene.battle._eigenheit_melden(gegner[1], "Probe")
	_check(int(auftrag["progress"]) == 1, "Auslösen zählt für den Auftrag")
	gegner[0].eigenheit = &"rudel"
	gegner[0].eigenheit_aufgehoben = &""
	gegner[0].statuses.clear()
	gs.merchant_orders.assign(auftraege_vorher)
	gs.eigenheit_wissen.assign(wissen_vorher)

	# Verteidigen: genau ein Ereignis, das nicht wie eine Schwächung klingt; an
	# einer 3D-Figur steht dazu das Kopfzeichen.
	var ereignisse: Array = []
	szene.battle.effekt.connect(func(d: Dictionary) -> void: ereignisse.append(d))
	szene._execute_plan(party[0])
	var klang: StringName = sfx.klang_fuer(ereignisse[0]) if ereignisse.size() == 1 else &""
	_check(ereignisse.size() == 1 and int(ereignisse[0].get("status", -1)) == Enums.Status.GUARD
		and klang != &"" and klang != &"debuff" and sfx.hat(klang),
		"Verteidigen meldet genau ein Ereignis mit eigenem Klang (%d Ereignisse, Klang „%s“)" % [ereignisse.size(), klang])
	gegner[0].add_status(Enums.Status.GUARD, 1, 50)
	szene._refresh_all()
	_check(szene._buehne.hat(party[0]) and (szene._buehne._eintraege[party[0]]["kopf"] as Array).is_empty()
		and (szene._panels[party[0]]["status"] as Label).text.contains(Battle.status_display_name(Enums.Status.GUARD)),
		"Held in der Arena: sein Zustand steht als Text auf der Karte, ohne Kopfzeichen")
	_check(str(szene._buehne._eintraege[gegner[0]]["kopf"]) == str([int(Enums.Status.GUARD)]),
		"ein verteidigender Gegner trägt das Schild-Zeichen über dem Kopf")

	var platzhalter: Control = szene._panels[gegner[0]]["sprite"]
	var portraet: Control = szene._panels[party[0]]["sprite"]
	einstellungen.bildschirm_wackeln = false
	szene._shake_sprite(gegner[0])
	szene._shake_sprite(party[0])
	var szene_aus: float = await ausschlag.call([platzhalter, portraet])
	einstellungen.bildschirm_wackeln = true
	szene._shake_sprite(gegner[0])
	var szene_an: float = await ausschlag.call([platzhalter])
	_check(szene_aus == 0.0 and szene_an > 0.0,
		"Gegner-Platzhalter und Porträt wackeln nur mit Bildschirm-Wackeln (aus %.3f, an %.3f)" % [szene_aus, szene_an])
	einstellungen.bildschirm_wackeln = wackeln_vorher
	szene.queue_free()
	gs.pending_battle = {}
	await _bilder(2)

	print("Co-op-Kampfansicht: Zeichen aus dem Netz-Stand:")
	var gast = load("res://scenes/battle/coop_battle_scene.tscn").instantiate()
	root.add_child(gast)
	await _bilder(3)
	gast._my_name = "Gastheld"
	# Wie über das Netz: JSON macht aus allen Zahlen Kommazahlen.
	var stand := func(lebt: bool) -> Dictionary:
		return JSON.parse_string(JSON.stringify({"round": 1, "order": [], "active": -1, "units": [
			{"id": 0, "side": "p", "name": "Gastheld", "hp": 50, "maxhp": 50, "mp": 9, "maxmp": 9, "alive": true,
				"sid": [Enums.Status.GUARD]},
			{"id": 1, "side": "e", "name": "Wolf", "hp": 20 if lebt else 0, "maxhp": 20, "alive": lebt, "arch": "wolf",
				"sid": [Enums.Status.WEAKEN, Enums.Status.BURN]}]}))
	gast._apply_state(stand.call(true))
	var gast_buehne = gast._buehne
	_check(gast_buehne.hat(1) and gast_buehne.hat(0) and (gast_buehne._eintraege[0]["kopf"] as Array).is_empty()
		and str(gast_buehne._eintraege[1]["kopf"]) == str([int(Enums.Status.BURN), int(Enums.Status.WEAKEN)])
		and (gast_buehne._eintraege[1]["status"] as Dictionary).has(int(Enums.Status.BURN)),
		"Gast: der Gegner trägt die Zeichen aus dem Zustand des Hosts")
	gast._apply_state(stand.call(false))
	_check((gast_buehne._eintraege[1]["kopf"] as Array).is_empty(), "Gast: ein gefallener Gegner trägt keine Zeichen mehr")
	gast.queue_free()
	await _bilder(2)


## Echte Kampfszene: drei Gegner verlassen den Kampf über alle Wege, die
## combatant_removed senden; die Szene muss sie von der Bühne abmelden.
func _test_kampfszene(gs: Node) -> void:
	print("Kampfszene: entfernte Gegner werden von der Bühne abgemeldet:")
	var party: Array[Combatant] = TestContent.make_party()
	gs.party = party
	gs.current_run = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var gegner: Array[Combatant] = []
	for i in 4:
		gegner.append(EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 3, rng))
	gs.pending_battle = {"enemy_id": -1, "is_boss": false, "enemies": gegner}
	var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	var battle: Battle = szene.battle
	var buehne = szene._buehne
	_check(buehne.hat(gegner[0]) and buehne.hat(gegner[3]), "alle Gegner stehen auf der Bühne")

	# 1) Metallschleim-Weg: entwischt sicher.
	gegner[0].flee_chance = 1.0
	_check(battle._try_flee(gegner[0]), "Gegner entwischt (_try_flee)")
	# 2) Taschendieb flieht mit dem Gold (Zufall: bis zu 500 Versuche).
	gegner[1].eigenheit = &"taschendieb"
	battle._diebe[gegner[1]] = 1
	var dieb_weg := false
	for i in 500:
		if battle._eigenheit_zug(gegner[1]):
			dieb_weg = true
			break
	_check(dieb_weg, "Dieb flieht (_eigenheit_zug)")
	# 3) Beschwörung endet.
	battle._remove_summon(gegner[2], "verpufft")
	await _bilder(4)
	for i in 3:
		_check(not buehne.hat(gegner[i]), "entfernter Gegner %d ist abgemeldet" % (i + 1))
	_check(buehne.hat(gegner[3]), "verbliebener Gegner bleibt auf der Bühne")

	# Nachrücker (wie der gestapelte Schleimkönig) muss sichtbar werden.
	var neu := EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 3, rng)
	battle.enemies.append(neu)
	szene._mana_faktor = 0.5  # Sonderregel Manaflut aktiv
	battle.combatant_added.emit(neu)
	_check(is_equal_approx(neu.kosten_mult, 0.5), "Manaflut gilt auch für Nachrücker")
	szene._mana_faktor = 1.0
	await _bilder(4)
	_check(buehne.hat(neu), "Nachrücker steht auf der Bühne")
	if buehne.hat(neu):
		var fig: Node3D = buehne._eintraege[neu]["fig"]
		_check(fig.visible, "Nachrücker ist sichtbar")

	print("Kampfszene: Pläne von außen werden streng geprüft:")
	var held: Combatant = battle.players[0]
	var held_id := int(szene._net_ids[held])
	var feind_id := int(szene._net_ids[gegner[3]])
	var plan: Dictionary = szene._plan_from_net(held, {"kind": "attack", "target": 99})
	_check(plan["kind"] == "defend" and String(plan.get("fehler", "")).contains("#99"),
		"Angriff auf unbekannte ID: Fehler statt stillem Ersatzziel")
	plan = szene._plan_from_net(held, {"kind": "attack", "target": held_id})
	_check(plan.has("fehler"), "Angriff auf den eigenen Helden wird abgelehnt")
	plan = szene._plan_from_net(held, {"kind": "attack", "target": feind_id})
	_check(plan["kind"] == "attack" and plan["target"] == gegner[3], "gültiger Angriff wird übernommen")
	var heilung := Skill.new()
	heilung.display_name = "Testheilung"
	heilung.blocks = [BlockLibrary.get_block(&"src_spell"), BlockLibrary.get_block(&"form_ally")]
	held.skills.insert(0, heilung)
	if heilung.is_valid(held):
		plan = szene._plan_from_net(held, {"kind": "skill", "skill": 0, "target": feind_id})
		_check(plan.has("fehler"), "Heil-Skill auf einen Gegner wird abgelehnt")
		plan = szene._plan_from_net(held, {"kind": "skill", "skill": 0, "target": held_id})
		_check(plan["kind"] == "skill" and plan["target"] == held, "Heil-Skill auf Verbündeten wird übernommen")
	else:
		_check(false, "Test-Heilskill ist gültig: " + heilung.fehler(held))
	held.skills.remove_at(0)

	print("Kampfszene: geplanter Rundenschutz wird dem Kampf gemeldet:")
	var abwehr := Skill.new()
	abwehr.display_name = "Testabwehr"
	abwehr.blocks = [BlockLibrary.get_block(&"src_koerper"), BlockLibrary.get_block(&"form_self"),
		BlockLibrary.get_block(&"tech_eiserne_abwehr")]
	var deckung := Skill.new()
	deckung.display_name = "Testdeckung"
	deckung.blocks = [BlockLibrary.get_block(&"src_koerper"), BlockLibrary.get_block(&"form_ally"),
		BlockLibrary.get_block(&"tech_deckung")]
	var gefaehrte: Combatant = battle.players[1]
	szene._plans[held] = {"kind": "skill", "skill": deckung, "target": gefaehrte}
	szene._plans[gefaehrte] = {"kind": "skill", "skill": abwehr, "target": gefaehrte}
	szene._plaene_anmelden()
	var gemeldet := {}
	for vormerkung in battle.geplanter_schutz:
		gemeldet[vormerkung["wirker"]] = vormerkung
	_check(gemeldet.size() == 2 and gemeldet.has(held) and gemeldet[held]["skill"] == deckung
		and gemeldet[held]["ziel"] == gefaehrte and gemeldet.has(gefaehrte) and gemeldet[gefaehrte]["skill"] == abwehr,
		"Deckung (mit Schützling) und Eiserne Abwehr sind für den Rundenbeginn vorgemerkt")
	battle.geplanter_schutz.clear()
	battle.vorrang.clear()
	szene._plans.clear()

	print("Kampfszene: Vorschau von Feuer und Gift (Direktschaden + Stacks) passt zum Kampf:")
	# Feuer und Gift treffen zum Teil direkt und legen den Rest als Stacks:
	# Die Vorschau nennt beides; Konzentration hebt nur den Direktschaden.
	var krit_an := battle.crit_enabled
	battle.crit_enabled = false  # die Vorschau rechnet ohne Krit („≈“)
	var stack_ziel: Combatant = gegner[3]
	stack_ziel.max_hp = 100000
	stack_ziel.hp = stack_ziel.max_hp
	# Genug Zauberschaden, damit auch der kleine Direktteil von Gift sichtbar wächst.
	var zauberschaden_vorher := held.innate_spell_damage
	held.innate_spell_damage = 300
	for element_test: Array in [[&"elem_fire", Enums.Status.BURN, Loc.pick("Brand", "burn")],
			[&"elem_poison", Enums.Status.POISON_DOT, Loc.pick("Gift", "poison")]]:
		var zauber := Skill.new()
		zauber.display_name = "Test " + String(element_test[0])
		zauber.blocks = [BlockLibrary.get_block(&"src_spell"), BlockLibrary.get_block(element_test[0])]
		var leiden: Enums.Status = element_test[1]
		battle._zug_serial += 1  # eine neue Aktion, wie nach next_turn()
		var teile_ohne := String(szene._estimate_action(held, zauber, stack_ziel)["text"]).trim_suffix(" !").split("  ")
		battle.concentrate(held)
		var vorschau_mit := String(szene._estimate_action(held, zauber, stack_ziel)["text"]).trim_suffix(" !")
		var teile_mit := vorschau_mit.split("  ")
		_check(teile_ohne.size() == 2 and teile_mit.size() == 2 and teile_ohne[0].begins_with("≈")
			and teile_mit[1] == teile_ohne[1] and teile_mit[1].begins_with("+") and teile_mit[1].ends_with(element_test[2])
			and teile_mit[0].to_int() > teile_ohne[0].to_int(),
			"%s: Vorschau nennt Direktschaden und Stacks, Konzentration hebt nur den Direktschaden (%s)"
			% [element_test[2], vorschau_mit])
		var stacks_vorher := int(stack_ziel.get_status(leiden).get("potency", 0))
		var hp_vorher := stack_ziel.hp
		held.mp = held.max_mp
		_check(battle.use_skill(held, zauber, stack_ziel), "%s-Zauber wird gewirkt" % element_test[2])
		var gelegt := int(stack_ziel.get_status(leiden).get("potency", 0)) - stacks_vorher
		var getroffen := hp_vorher - stack_ziel.hp
		_check(gelegt > 0 and getroffen > 0
			and vorschau_mit == Loc.pick("≈%d Schaden", "≈%d damage") % getroffen + "  +%d %s" % [gelegt, element_test[2]],
			"%s: die Vorschau nennt genau den Direktschaden (%d) und die Stacks (%d), die der Kampf macht"
			% [element_test[2], getroffen, gelegt])
		_check(not held.has_status(Enums.Status.FOCUS), "%s-Zauber verbraucht die Konzentration" % element_test[2])

	print("Kampfszene: Vorschau von Wasser und Erde (und der Boni auf Durchnässte) passt zum Kampf:")
	# Wasser nennt „Durchnässt“; Erde rechnet gegen Rüstung als Stumpf und
	# nennt auf durchnässte Ziele den Schlamm; Blitz und Feuer zeigen den
	# Bonus bzw. den halben Brand in ihren Zahlen.
	stack_ziel.statuses.clear()
	stack_ziel.armor = 6
	stack_ziel.natur_klasse = Enums.ArmorClass.PLATE
	stack_ziel.magic_resist = 4
	var nass_name := Battle.status_display_name(Enums.Status.DURCHNAESST)
	var schaden_text := Loc.pick("≈%d Schaden", "≈%d damage")
	var element_zauber := func(id: StringName) -> Skill:
		var zauber := Skill.new()
		zauber.display_name = "Test " + String(id)
		zauber.blocks = [BlockLibrary.get_block(&"src_spell"), BlockLibrary.get_block(id)]
		return zauber
	# Wirkt den Zauber und gibt [Vorschautext, Direktschaden] zurück.
	var wirken := func(id: StringName) -> Array:
		var zauber: Skill = element_zauber.call(id)
		var text := String(szene._estimate_action(held, zauber, stack_ziel)["text"])
		var hp_vorher := stack_ziel.hp
		held.mp = held.max_mp
		battle.use_skill(held, zauber, stack_ziel)
		return [text, hp_vorher - stack_ziel.hp]
	var wasser: Array = wirken.call(&"elem_water")
	_check(wasser[1] > 0 and String(wasser[0]).trim_suffix(" !") == schaden_text % wasser[1] + "  " + nass_name
		and stack_ziel.has_status(Enums.Status.DURCHNAESST),
		"Wasser: die Vorschau nennt den Direktschaden des Kampfs und „%s“ (%s)" % [nass_name, wasser[0]])
	stack_ziel.get_status(Enums.Status.DURCHNAESST)["turns"] = 9
	var wasser_nochmal := String(szene._estimate_action(held, element_zauber.call(&"elem_water"), stack_ziel)["text"])
	_check(not wasser_nochmal.contains(nass_name)
		and wasser_nochmal.ends_with("!") == (stack_ziel.element_faktor(Enums.Element.WATER) > 1.0),
		"Wasser auf ein schon durchnässtes Ziel: nur der Schaden, kein Bonus (%s)" % wasser_nochmal)
	var magisch := szene._estimate_action(held, element_zauber.call(&"elem_dark"), stack_ziel)["text"] as String
	var erde: Array = wirken.call(&"elem_earth")
	_check(erde[1] > 0 and erde[0] == schaden_text % erde[1] + "  " + Loc.pick("Schlamm", "mud") + " !"
		and stack_ziel.has_status(Enums.Status.SLOW) and stack_ziel.armor_shred == Battle.ERDE_ZERTRUEMMERN,
		"Erde auf Durchnässte: Schaden des Kampfs gegen die Rüstung, dazu „Schlamm“ (%s)" % erde[0])
	_check(erde[1] != magisch.to_int(), "Erde rechnet anders als ein magischer Treffer (Rüstung statt Magieresistenz)")
	var erde_zwei: Array = wirken.call(&"elem_earth")
	_check(erde_zwei[1] > erde[1] and String(erde_zwei[0]).begins_with(schaden_text % erde_zwei[1]),
		"der zweite Erdtreffer: die Vorschau kennt die zertrümmerte Rüstung (%d > %d)" % [erde_zwei[1], erde[1]])
	stack_ziel.statuses.clear()
	var blitz_trocken := String(szene._estimate_action(held, element_zauber.call(&"elem_lightning"), stack_ziel)["text"])
	stack_ziel.add_status(Enums.Status.DURCHNAESST, 9, 0)
	var blitz: Array = wirken.call(&"elem_lightning")
	_check(blitz[0] == schaden_text % blitz[1] + " !"
		and absi(blitz[1] - roundi(blitz_trocken.to_int() * Battle.NASS_BLITZ_FAKTOR)) <= 1,
		"Blitz auf Durchnässte: Vorschau = Kampf, ×1,5 gegenüber trocken (%s, trocken %s)" % [blitz[0], blitz_trocken])
	stack_ziel.statuses.clear()
	stack_ziel.add_status(Enums.Status.DURCHNAESST, 9, 0)
	var eis_text := String(szene._estimate_action(held, element_zauber.call(&"elem_ice"), stack_ziel)["text"])
	_check(eis_text.contains(Loc.pick("Einfrieren ×2", "freeze ×2")) and eis_text.ends_with("!"),
		"Eis auf Durchnässte: die Vorschau nennt die doppelte Einfrier-Chance (%s)" % eis_text)
	var feuer: Array = wirken.call(&"elem_fire")
	var brand := int(stack_ziel.get_status(Enums.Status.BURN).get("potency", 0))
	_check(String(feuer[0]).trim_suffix(" !") == schaden_text % feuer[1] + "  +%d %s" % [brand, Loc.pick("Brand", "burn")],
		"Feuer auf Durchnässte: die Vorschau nennt den halbierten Brand des Kampfs (%s)" % feuer[0])
	stack_ziel.statuses.clear()
	stack_ziel.armor_shred = 0
	battle.crit_enabled = krit_an
	held.innate_spell_damage = zauberschaden_vorher

	print("Kampfszene: Host hängt nie an einem abwesenden Mitspieler:")
	szene._awaiting_remote[held] = 77
	szene._show_waiting_panel()
	var knopf_texte: Array[String] = []
	for k in szene._action_box.get_children():
		if k is Button:
			knopf_texte.append((k as Button).text)
	_check(knopf_texte.has(Loc.pick("%s verteidigt", "%s defends") % held.display_name),
		"Warte-Panel bietet „%s verteidigt“ an %s" % [held.display_name, knopf_texte])
	szene._fuer_gast_verteidigen(held)
	_check(not szene._awaiting_remote.has(held) and String(szene._plans[held].get("kind", "")) == "defend",
		"Host lässt den Mitspieler verteidigen, der Kampf läuft weiter")
	szene._plans.erase(held)

	print("Kampfmenü: Blutpreis zählt HP statt MP:")
	var blut := Skill.new()
	blut.display_name = "Bluthieb"
	blut.blocks = [BlockLibrary.get_block(&"src_weapon"), BlockLibrary.get_block(&"mod_blutpreis")]
	var kui: GDScript = load("res://scripts/ui/kampf_ui.gd")
	var knopf: Button = kui.skill_knopf(blut, held, 0)
	_check(not knopf.disabled and knopf.text.contains("HP"),
		"mit 0 MP wählbar, Kosten in HP („%s“)" % knopf.text)
	var knapp: Button = kui.skill_knopf(blut, held, 0, 1)
	_check(knapp.disabled, "mit 1 HP gesperrt (Blutpreis tötet nie selbst)")
	knopf.free()
	knapp.free()

	print("Kampfszene: Ergebnisfenster aus der Bildschirm-Vorlage:")
	var bildschirm = load("res://scripts/ui/bildschirm.gd")
	# Niederlage auf Ebene 5: ein Boss ist besiegt (Einstieg bis Ebene 4), dazu
	# etwas Bilanz.
	var tiefste_vorher: int = gs.tiefste_ebene
	gs.tiefste_ebene = 3
	gs.current_run = TestContent.lauf_dict(4)
	gs.bilanz_add("kaempfe", 2)
	gs.bilanz_add("xp", 70)
	szene._on_battle_ended(false)
	await _bilder(2)
	var fokus := root.gui_get_focus_owner()
	_check(fokus is Button and (fokus as Button).text == Loc.pick("Zurück in die Stadt", "Back to town"),
		"Niederlage: Fokus auf „Zurück in die Stadt“")
	var fenster_da := false
	var fenster_texte: Array[String] = []
	for tafel in szene.find_children("*", "PanelContainer", true, false):
		if (tafel as Control).custom_minimum_size.x == bildschirm.FENSTER_BREITE and tafel.get_parent() is CenterContainer:
			fenster_da = fenster_da or tafel.is_ancestor_of(fokus)
			for label in tafel.find_children("*", "Label", true, false):
				if (label as Label).is_visible_in_tree():
					fenster_texte.append((label as Label).text)
	_check(fenster_da, "Ergebnis sitzt in Bildschirm.fenster")
	var erwartet: Array[String] = gs.niederlage_zeilen()
	var fehlend: Array[String] = []
	for zeile in erwartet:
		if not fenster_texte.has(zeile):
			fehlend.append(zeile)
	_check(erwartet.size() >= 7 and fehlend.is_empty(),
		"Niederlage zeigt alle Zeilen (was bleibt, Wiedereinstieg, Heilung, Lauf-Bilanz) — fehlend: %s" % [fehlend])
	_check(fenster_texte.has(Loc.pick("Wiedereinstieg bis Ebene %d.", "Re-entry up to floor %d.") % 4)
		and fenster_texte.has(Loc.pick("Die Party wird geheilt.", "The party is healed."))
		and "\n".join(fenster_texte).contains("+70 XP"), "darunter Wiedereinstieg bis Ebene 4, Heilung und +70 XP")
	_check(szene._bilanz().is_empty() and not "\n".join(fenster_texte).contains(Loc.pick("Brüche", "Breaks")),
		"ohne Boss keine Zeile zu Brüchen und Aufladungen")
	# Der Abschluss (Knopf oder Fenster-X) beendet den Lauf als Niederlage.
	_check(gs.kampf_abschluss.is_valid(), "Niederlage: Abschluss ist vorgemerkt")
	gs.vor_kampf_beenden()
	_check(gs.current_run.is_empty() and String(gs.letzter_lauf.get("ausgang", "")) == "niederlage"
		and int(gs.letzter_lauf.get("ebene", 0)) == 5, "Abschluss: Lauf beendet, als Niederlage auf Ebene 5 gemerkt")
	_check(gs.tiefste_ebene == 3, "die Niederlage lässt den tiefsten Einstieg stehen")
	gs.tiefste_ebene = tiefste_vorher
	gs.letzter_lauf = {}
	szene.queue_free()
	gs.pending_battle = {}
	await _bilder(2)


## Co-op-Gast: Auch sein Niederlage-Bildschirm sagt, was Sache ist — die
## Karte gehört dem Host, XP und Beute liegen schon im eigenen Spielstand.
func _test_gast_niederlage() -> void:
	print("Co-op-Kampfansicht: Niederlage-Bildschirm des Gasts:")
	var szene = load("res://scenes/battle/coop_battle_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	szene._on_battle_ended({"victory": false})
	await _bilder(2)
	var texte: Array[String] = []
	for label in szene._result_overlay.find_children("*", "Label", true, false):
		texte.append((label as Label).text)
	_check(texte.has(Loc.pick("Niederlage …", "Defeat …")) and "\n".join(texte).contains(
		Loc.pick("XP und Beute bleiben.", "XP and loot are kept.")),
		"Niederlage nennt, dass XP und Beute bleiben %s" % [texte])
	var fokus := root.gui_get_focus_owner()
	_check(fokus is Button and (fokus as Button).text == Loc.pick("Zurück in den Dungeon", "Back to the dungeon")
		and szene._result_overlay.is_ancestor_of(fokus), "Fokus auf „Zurück in den Dungeon“")
	szene.queue_free()
	await _bilder(2)
	# Sieg und Flucht bleiben ohne diese Zeile.
	szene = load("res://scenes/battle/coop_battle_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	szene._on_battle_ended({"victory": false, "fled": true})
	await _bilder(1)
	texte = []
	for label in szene._result_overlay.find_children("*", "Label", true, false):
		texte.append((label as Label).text)
	_check(not "\n".join(texte).contains(Loc.pick("XP und Beute bleiben.", "XP and loot are kept.")),
		"nach einer Flucht steht die Zeile nicht da")
	szene.queue_free()
	await _bilder(2)


## Niederlage gegen einen Boss: eine Zeile mit den Zahlen aus Battle.bilanz, beim
## Gast aus dem Zustandspaket des Hosts und in seiner Sprache.
func _test_boss_bilanz(gs: Node) -> void:
	print("Ergebnisfenster: Zahlen eines verlorenen Bosskampfs (Host und Gast):")
	var netz: Node = root.get_node(^"Net")
	for fall: Array in [
			[{"brueche": 0, "aufladungen": 3, "verhindert": 1}, "Brüche: 0 · Aufladungen: 3, davon verhindert: 1",
				"Breaks: 0 · Charge-ups: 3, prevented: 1"],
			[{"brueche": 2, "aufladungen": 0, "verhindert": 0}, "Brüche: 2", "Breaks: 2"]]:
		var szene := _gewoehnlicher_boss(gs, &"wolf")
		await _bilder(3)
		szene.battle.bilanz = fall[0]
		var gast := await _gast_dazu(szene)
		szene._on_battle_ended(false)
		_check(_label_texte(szene).has(fall[1]), "Host: „%s“" % fall[1])
		Loc.set_language("en")
		gast._on_battle_ended({"victory": false})
		_check(_label_texte(gast._result_overlay).has(fall[2]), "Gast (en): „%s“" % fall[2])
		Loc.set_language("de")
		# Der nächste Kampf beginnt ohne alte Zahlen, falsche Felder stören nicht.
		gast._on_new_battle({"host": "Host", "fighters": [netz.my_hero_name()]})
		gast._apply_state({"round": 1, "units": [], "bilanz": "x"})
		gast._on_battle_ended({"victory": false})
		_check(not "\n".join(_label_texte(gast._result_overlay)).contains("Brüche"), "Gast: neuer Kampf ohne Zahlen, keine Zeile")
		gast.queue_free()
		szene.queue_free()
		gs.pending_battle = {}
		gs.kampf_abschluss = Callable()
		await _bilder(2)


## Die Bosse der Ebenen 3 und 6 haben eine Standfestigkeit, aber weder Signatur
## noch Phasen: Ihr Banner zeigt nur den Namen, ohne leere Leiste darunter.
func _test_frueher_boss(gs: Node) -> void:
	print("Kampfszene: Bosse der Ebenen 3 und 6:")
	gs.first_time("kampf")
	for ebene in [2, 5]:
		gs.party = TestContent.make_party()
		gs.current_run = {}
		var karte := HauptDungeon.karte_fuer(ebene)
		var rng := RandomNumberGenerator.new()
		rng.seed = EnemyFactory.encounter_seed(karte, ebene, -1)
		gs.pending_battle = {"enemy_id": -1, "is_boss": false, "enemies": EnemyFactory.make_encounter(karte, rng, true, ebene)}
		var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
		root.add_child(szene)
		await _bilder(4)
		var bosse: Array = szene.battle.enemies.filter(func(f: Combatant) -> bool: return f.is_boss)
		_check(bosse.size() == 1, "Ebene %d: ein Boss" % (ebene + 1))
		if bosse.size() == 1:
			var stand: Control = szene._panels[bosse[0]]["schild"]["stand"]
			_check(stand.visible and _label_texte(stand) == ["Standfestigkeit %d/%d" % [Battle.STAND_PUNKTE, Battle.STAND_PUNKTE]],
				"Ebene %d: Leiste „%s“" % [ebene + 1, _label_texte(stand)])
			var leisten: Array = []
			for kind in szene.get_children():
				if kind is Control and (kind as Control).z_index == 50 and not kind is Label:
					leisten = kind.get_children()
			_check(leisten.size() == 2 and (leisten[0] as Control).visible and leisten.all(func(l: Control) -> bool:
				return l.visible != _label_texte(l).all(func(t: String) -> bool: return t.is_empty())),
				"Ebene %d: Banner %s, keine leere Leiste" % [ebene + 1, leisten.map(_label_texte)])
		szene.queue_free()
		gs.pending_battle = {}
		await _bilder(2)


## Das Hinweisfenster des ersten Kampfs erklärt die Befehle: Bei einem Hinterhalt
## kommt es erst nach der Runde der Gegner.
func _test_hinweis_erster_kampf(gs: Node) -> void:
	print("Kampfszene: Hinweis zum ersten Kampf:")
	var titel := Loc.pick("Dein erster Kampf", "Your first battle")
	for hinterhalt in [false, true]:
		gs.hints_seen.erase("kampf")
		var szene := _menue_kampf(gs, TestContent.make_party(), Battle.HINTERHALT if hinterhalt else Battle.KEINE_UEBERRASCHUNG)
		await _bilder(3)
		if hinterhalt:
			_check(szene._resolving and not _label_texte(szene).has(titel) and not "kampf" in gs.hints_seen,
				"Hinterhalt: kein Fenster, solange die Gegner handeln")
			_check(await _runde_abwarten(szene), "die erste Befehlsphase steht")
		_check(szene._active != null and _label_texte(szene).count(titel) == 1 and "kampf" in gs.hints_seen,
			"%s: das Fenster steht über dem Befehlsmenü" % ("nach dem Hinterhalt" if hinterhalt else "ohne Hinterhalt"))
		_check(_fokus_text() == "OK", "Fokus auf „OK“ („%s“)" % _fokus_text())
		szene.queue_free()
		gs.pending_battle = {}
		await _bilder(2)


## Gegner-Schilder und Zugleiste: Name, HP-Balken und Werte stehen in einer
## dunklen Plakette (vorher frei und kontrastarm auf dem Hallenboden), die
## Rüstungslücke als Chip; die Zugleiste hebt den Handelnden hervor, ohne
## zwischen Befehls- und Rundenphase zu springen.
func _test_schild_und_zugleiste(gs: Node) -> void:
	print("Kampfszene: Gegner-Schilder und Zugleiste:")
	Loc.set_language("de")
	var party: Array[Combatant] = TestContent.make_party()
	var szene := _menue_kampf(gs, party)
	await _bilder(4)
	var kui: GDScript = load("res://scripts/ui/kampf_ui.gd")
	var gegner: Array[Combatant] = szene.battle.enemies
	var plaketten := true
	var werte_ok := true
	var rechtecke: Array[Rect2] = []
	for wolf in gegner:
		var panel: Dictionary = szene._panels[wolf]
		var schild: Dictionary = panel.get("schild", {})
		var tafel := schild.get("root") as PanelContainer
		var stil := tafel.get_theme_stylebox("panel") as StyleBoxFlat if tafel != null else null
		plaketten = plaketten and stil != null and stil.bg_color.a >= 0.6 and stil.bg_color.get_luminance() < 0.2 \
			and tafel.is_ancestor_of(panel["name"]) and tafel.is_ancestor_of(panel["hp"]) \
			and (panel["hp"] as Control).get("_rahmen") != null and tafel.mouse_filter == Control.MOUSE_FILTER_IGNORE
		var werte: Dictionary = szene.abwehr_werte(wolf)
		var text: String = werte["ruestung"] + ((" (%s ▲)" % werte["luecke"]) if werte["luecke"] != "" else "") \
			+ "\n" + werte["magie"]
		werte_ok = werte_ok and (schild["ruestung"] as Label).text == werte["ruestung"] \
			and (schild["magie"] as Label).text == werte["magie"] and (schild["werte"] as Control).visible \
			and (schild["luecke"] as Control).visible == (werte["luecke"] != "") and szene.abwehr_text(wolf) == text
		if tafel != null:
			rechtecke.append(tafel.get_global_rect())
	_check(plaketten, "Name und HP-Balken (mit Rahmen) stehen in einer dunklen Plakette, Klicks gehen durch")
	_check(werte_ok and String(szene.abwehr_werte(gegner[0])["ruestung"]).begins_with("Rüstung −"),
		"Wertzeile im Schild = Abwehrwerte, der Tooltip-Text bleibt „Rüstung … (Art ▲)⏎Magie …“")
	var frei := rechtecke.size() == gegner.size()
	for i in rechtecke.size() - 1:
		frei = frei and not rechtecke[i].intersects(rechtecke[i + 1])
	_check(frei, "die Schilder benachbarter Gegner überlappen nicht")
	# Lücke der Rüstung: als Chip, sobald eine Schadensart klar besser durchgeht.
	var chip_schild: Dictionary = szene._panels[gegner[0]]["schild"]
	var spanne: Dictionary = kui.abwehr_texte({"hieb": 38, "tief": 24, "hoch": 38, "magie": 57, "arten": [Enums.PhysicalSubtype.PIERCE]})
	_check(spanne["ruestung"] == "Rüstung −24 bis −38 %", "Spanne der Rüstung: „%s“" % spanne["ruestung"])
	kui.schild_werte(chip_schild, spanne["ruestung"], spanne["magie"], "Stich")
	await _bilder(2)
	var wert_labels: Array[Label] = [chip_schild["ruestung"], chip_schild["magie"]]
	var werte_zeile: Control = chip_schild["werte"]
	_check(is_equal_approx(wert_labels[0].position.y, wert_labels[1].position.y),
		"Rüstung und Magie stehen auch mit Spanne in einer Zeile (Platz %d px, Bedarf %d px, Schild %d px)"
		% [int(werte_zeile.size.x), ceili(wert_labels[0].get_minimum_size().x + wert_labels[1].get_minimum_size().x
		+ werte_zeile.get_theme_constant("h_separation")), int((chip_schild["root"] as Control).size.x)])
	var chip: Control = chip_schild["luecke"]
	_check(chip.visible and (chip.get_child(0) as Label).text == "▲ Stich" and (chip_schild["chips"] as Control).visible,
		"Rüstungslücke steht als Chip „▲ Stich“ in der Chip-Zeile")
	kui.schild_werte(chip_schild, "Rüstung −4 %", "Magie −17 %", "")
	var andere := (chip_schild["chips"] as Control).get_children().any(func(k: Node) -> bool:
		return k != chip and (k as Control).visible)
	_check(not chip.visible and (chip_schild["chips"] as Control).visible == andere,
		"ohne Lücke verschwindet der Chip; eine leere Chip-Zeile bleibt weg")

	# Zielwahl: Fokusrahmen und Tooltip wie zuvor, dazu der Ring am Boden.
	szene._begin_target_selection(null)
	await _bilder(3)
	var fokus := root.gui_get_focus_owner()
	_check(fokus == szene._enemy_buttons[gegner[0]] and not (fokus as Button).tooltip_text.is_empty(),
		"Zielwahl: Fokus auf dem ersten Gegner, sein Tooltip steht")
	_check(is_same(szene._buehne._ziel, gegner[0]), "Zielwahl: der Bodenring markiert den Gegner mit dem Fokus")
	(szene._enemy_buttons[gegner[1]] as Button).grab_focus()
	_check(is_same(szene._buehne._ziel, gegner[1]), "der Ring folgt dem Fokus")
	var zurueck: Button = kui.zurueck_knopf(szene._action_box)
	zurueck.pressed.emit()
	await _bilder(2)
	_check(szene._buehne._ziel == null, "Zielwahl verlassen: kein Ring mehr")

	# Zugleiste.
	var leiste: HBoxContainer = szene._turn_bar
	var hoehe_befehl := leiste.size.y
	var felder := leiste.get_children().filter(func(k: Node) -> bool: return k is PanelContainer and not k.is_queued_for_deletion())
	_check(felder.size() == party.size() + gegner.size() and is_equal_approx(hoehe_befehl, float(kui.ZUG_HOEHE)),
		"Zugleiste: ein Feld je Kämpfer (%d), feste Höhe %d px" % [felder.size(), int(hoehe_befehl)])
	var bild_klein: float = (felder[0] as Control).get_child(0).custom_minimum_size.x
	_check(bild_klein >= 28.0, "Porträts der Zugleiste sind größer als früher (%d px, vorher 22)" % int(bild_klein))
	# Rundenphase: der Handelnde vorn, dahinter der Rest der Runde.
	szene.battle._queue.assign(gegner)
	szene._resolving = true
	szene._refresh_turn_bar()
	await _bilder(2)
	felder = leiste.get_children().filter(func(k: Node) -> bool: return k is PanelContainer and not k.is_queued_for_deletion())
	var erstes := felder[0] as PanelContainer
	var zweites := felder[1] as PanelContainer
	var rahmen := erstes.get_theme_stylebox("panel") as StyleBoxFlat
	var rahmen_2 := zweites.get_theme_stylebox("panel") as StyleBoxFlat
	_check(erstes.size.x > zweites.size.x and rahmen.border_color == Stil3D.PAL["gold"]
		and rahmen.border_width_left > rahmen_2.border_width_left and rahmen_2.border_color != Stil3D.PAL["gold"],
		"wer handelt, steht größer im Goldrahmen (%d px gegen %d px)" % [int(erstes.size.x), int(zweites.size.x)])
	_check(is_equal_approx(leiste.size.y, hoehe_befehl), "die Leiste springt zwischen Befehls- und Rundenphase nicht (%d px)" % int(leiste.size.y))
	szene._resolving = false
	szene.battle._queue.clear()
	szene.queue_free()
	gs.pending_battle = {}
	await _bilder(2)


## Co-op-Gast: Der Boss-Tod läuft auch bei ihm (die Bühne spielt ihn, sobald
## der Zustand des Hosts den Boss als gefallen meldet), sein Ergebnisfenster
## wartet ebenso; der Aufstieg des eigenen Helden lässt dessen Karte aufleuchten.
func _test_gast_boss_tod() -> void:
	print("Co-op-Kampfansicht: Boss-Tod und Level-Up beim Gast:")
	var sfx: Node = root.get_node(^"Sfx")
	var szene = load("res://scenes/battle/coop_battle_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	szene._my_name = "Gastheld"
	var zustand := func(boss_lebt: bool) -> Dictionary:
		return {"round": 1, "order": [], "active": -1, "units": [
			{"id": 0, "side": "p", "name": "Gastheld", "hp": 50, "maxhp": 50, "mp": 9, "maxmp": 9, "alive": true},
			{"id": 1, "side": "e", "name": "Boss: Wolf", "hp": 40 if boss_lebt else 0, "maxhp": 40, "alive": boss_lebt,
				"boss": true, "arch": "wolf"},
			{"id": 2, "side": "e", "name": "Wolf", "hp": 20 if boss_lebt else 0, "maxhp": 20, "alive": boss_lebt, "arch": "wolf"}]}
	szene._apply_state(zustand.call(true))
	await _bilder(8)  # Boss-Stimmung folgt drei Bilder nach dem ersten Zustand
	var buehne = szene._buehne
	_check(buehne.stirbt_als_boss(1) and not buehne.stirbt_als_boss(2), "Gast: der Boss ist für den Boss-Tod vorgemerkt")
	var schild: Dictionary = szene._panels[1].get("schild", {})
	_check(schild.has("root") and (schild["root"] as Control).is_ancestor_of(szene._panels[1]["hp"])
		and not (schild["werte"] as Control).visible,
		"Gast: Gegner-Schild wie beim Host, ohne Abwehrwerte im Paket keine Wertzeile")
	sfx._zuletzt.erase(&"level_up")
	var effekte_vorher: int = buehne.effekte.get_child_count()
	szene._apply_state(zustand.call(false))
	_check(buehne.effekte.get_child_count() - effekte_vorher >= 30 and buehne.boss_tod_rest() > 0.0,
		"Gast: der Begleiter verpufft wie gehabt, der Boss nicht (er bekommt seine Inszenierung)")
	_check(buehne.effekte.get_child_count() - effekte_vorher < 55, "Gast: keine zweite Rauchwolke für den Boss")
	szene._last_gains = {"xp": 10, "gold": 5, "levels_gained": 1, "hero_level": 2}
	var start := Time.get_ticks_msec()
	szene._on_battle_ended({"victory": true})
	var fenster: Control = szene._result_overlay
	_check(fenster != null and not fenster.visible and not sfx._zuletzt.has(&"level_up"),
		"Gast: das Ergebnisfenster wartet auf den Zerfall des Bosses")
	while not fenster.visible and Time.get_ticks_msec() - start < 6000:
		await process_frame
	var dauer := (Time.get_ticks_msec() - start) / 1000.0
	await _bilder(2)
	var fokus := root.gui_get_focus_owner()
	_check(fenster.visible and dauer >= 1.0 and buehne.boss_tod_rest() == 0.0 and fokus is Button
		and fenster.is_ancestor_of(fokus), "Gast: Fenster nach dem Zerfall (%.1f s), Fokus auf seinem Knopf" % dauer)
	_check(_label_texte(fenster).has("Gastheld erreicht Level 2!\n+5 Statuspunkte · +2 Skillpunkte (Waffen-Training) · HP und MP voll")
		and not "\n".join(_label_texte(fenster)).contains("Anlegen im Inventar"), "Gast: die Aufstiegszeile wie beim Host, ohne Funde kein „Anlegen“")
	_check(_kopf_abstaende(fenster) == [load("res://scripts/ui/ui_theme.gd").FENSTER_ABSTAND],
		"Gast: Ergebnisfenster hält den Zeilenabstand des Themes %s" % [_kopf_abstaende(fenster)])
	var blitze: Array = szene.get_children().filter(func(k: Node) -> bool:
		return k is ColorRect and k.get_index() < fenster.get_index())
	_check(sfx._zuletzt.has(&"level_up") and blitze.size() == 1
		and (blitze[0] as ColorRect).get_global_rect().is_equal_approx((szene._panels[0]["root"] as Control).get_global_rect()),
		"Gast: Level-Up-Klang, die eigene Karte leuchtet unter dem Fenster auf")
	szene.queue_free()
	await _bilder(2)


## Co-op-Gast: Eine aufgehobene Gruppen-Rolle ändert nur den Namen am selben
## Schild; das Ergebnisfenster nennt den Blitzsieg aus dem Beute-Paket.
func _test_gast_rolle_und_blitz() -> void:
	print("Co-op-Kampfansicht: aufgehobene Rolle und Blitzsieg beim Gast:")
	var szene = load("res://scenes/battle/coop_battle_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	szene._my_name = "Gastheld"
	var zustand := func(gegner: String) -> Dictionary:
		return {"round": 1, "order": [], "active": -1, "units": [
			{"id": 0, "side": "p", "name": "Gastheld", "hp": 50, "maxhp": 50, "mp": 9, "maxmp": 9, "alive": true},
			{"id": 1, "side": "e", "name": gegner, "hp": 20, "maxhp": 20, "alive": true, "arch": "wolf"}]}
	szene._apply_state(zustand.call("Leibwache: Wolf"))
	await _bilder(2)
	var panel: Control = szene._panels[1]["root"]
	szene._apply_state(zustand.call("Wolf"))
	await _bilder(2)
	_check(szene._panels[1]["root"] == panel and (szene._panels[1]["schild"]["name"] as Label).text == "Wolf",
		"Gast: derselbe Gegner behält sein Schild, der Name wechselt")
	szene._last_gains = {"xp": 10, "gold": 26, "blitz": 6.0, "blitz_runde": 2.0}  # aus JSON: Kommazahlen
	szene._on_battle_ended({"victory": true})
	var texte: Array = szene._result_overlay.find_children("*", "Label", true, false) \
		.map(func(l: Node) -> String: return (l as Label).text)
	_check(texte.any(func(t: String) -> bool:
		return t.begins_with(Loc.pick("Blitzsieg", "Swift victory")) and t.ends_with("(+6)")),
		"Gast: Ergebnisfenster nennt den Blitzsieg %s" % [texte])
	szene.queue_free()
	await _bilder(2)


## Co-op-Gast: Funde aus dem Beute-Paket sind mit W/S anwählbar, tragen ihre
## Marken und zeigen die Item-Karte.
func _test_gast_funde() -> void:
	print("Co-op-Kampfansicht: Funde beim Gast:")
	# Eigener Held mit offenen Statuspunkten: das Fenster bekommt „Punkte verteilen“.
	var gs: Node = root.get_node(^"GameState")
	var netz: Node = root.get_node(^"Net")
	var party_vorher: Array[Combatant] = gs.party
	var name_vorher: String = netz._my_hero_name
	var held := Combatant.create("Gastheld", StatBlock.new(), true)
	held.stat_points = 3
	gs.party = [held] as Array[Combatant]
	netz._my_hero_name = "Gastheld"
	var szene = load("res://scenes/battle/coop_battle_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	var teil := ItemLibrary.make_item(&"schwert", 7).to_dict()
	szene._last_gains = {"xp": 10, "gold": 40, "items": [teil, teil], "ueberschuss": 3, "ueberschuss_gold": 30,
		"marken": [{"neu": true, "besser": ["Gastheld"]}, {}], "verkauft_anzahl": 4, "verkauft_gold": 17}
	szene._on_battle_ended({"victory": true})
	await _bilder(3)
	var funde: Array = szene._result_overlay.find_children("*", "BeuteZeile", true, false)
	var texte: Array = szene._result_overlay.find_children("*", "Label", true, false) \
		.map(func(l: Node) -> String: return (l as Label).text)
	_check(funde.size() == 2 and BeuteMarken.neu_text() in texte
		and BeuteMarken.besser_text(["Gastheld"]) in texte, "Gast: zwei Funde, der erste mit Marken %s" % [texte])
	_check(texte.any(func(t: String) -> bool: return t.contains("+30 Gold")), "Gast: Zeile der weiteren Funde")
	_check(texte.count(Loc.pick("Anlegen im Inventar (Taste I)", "Equip in the inventory (key I)")) == 1,
		"Gast: unter den Funden steht, wo man sie anlegt")
	_check(texte.any(func(t: String) -> bool:
		return t.begins_with(Loc.pick("Automatisch verkauft: 4", "Sold automatically: 4")) and t.contains("+17")),
		"Gast: Sammelzeile des Auto-Verkaufs")
	var punkte: Array = szene._result_overlay.find_children("*", "Button", true, false) \
		.filter(func(b: Node) -> bool: return b.is_in_group(&"punkte_knopf"))
	_check(punkte.size() == 1, "Gast: „Punkte verteilen“ steht im Fenster")
	var start := root.gui_get_focus_owner()
	_check(start is Button, "Gast: Startfokus auf dem Knopf")
	if funde.size() == 2 and start is Button and punkte.size() == 1:
		_check(start.find_valid_focus_neighbor(SIDE_TOP) == punkte[0]
			and punkte[0].find_valid_focus_neighbor(SIDE_BOTTOM) == start,
			"Gast: W/S erreicht „Punkte verteilen“")
		_check(punkte[0].find_valid_focus_neighbor(SIDE_TOP) == funde[1]
			and funde[1].find_valid_focus_neighbor(SIDE_BOTTOM) == punkte[0], "Gast: darüber liegen die Funde")
		funde[1].grab_focus()
		await _bilder(3)
		_check(funde[1].karte_offen(), "Gast: die Item-Karte steht neben dem Fund")
	szene.queue_free()
	await _bilder(2)
	gs.party = party_vorher
	netz._my_hero_name = name_vorher


## Boss-Sieg in der Kampfszene: Der Abschluss steht sofort (Beute, Lauf-Stand,
## Fenster-X), das Ergebnisfenster kommt erst nach dem Zerfall des Bosses und
## sperrt dann die Bestätigen-Taste kurz. Level-Up: der Klang einmal, die
## Karten der aufgestiegenen Helden leuchten auf.
func _test_boss_sieg(gs: Node) -> void:
	print("Kampfszene: Boss-Sieg — Ergebnis nach dem Zerfall, Level-Up-Leuchten:")
	var sfx: Node = root.get_node(^"Sfx")
	var party: Array[Combatant] = TestContent.make_party()
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	gs.party = party
	gs.start_run()
	gs.current_run["card"] = TestContent.karte(17, 5)
	var level_vorher := {}
	for held in party:
		held.xp = held.xp_to_next() - 1  # steigt mit dem Sieg auf
		level_vorher[held] = held.level
	var boss := EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 3, rng)
	boss.is_boss = true
	var gegner: Array[Combatant] = [boss, EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 3, rng)]
	# Als gewöhnlicher Kampf verbucht (kein Rastlager im Test), mit einer
	# Boss-Figur auf der Bühne.
	gs.pending_battle = {"enemy_id": 5, "is_boss": false, "enemies": gegner, "ueberraschung": 0}
	var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(8)  # Boss-Auftritt: die Bühne kennt den Boss nach drei Bildern
	var buehne = szene._buehne
	_check(buehne.stirbt_als_boss(boss) and sfx._zuletzt.has(&"boss_auftritt"),
		"Boss-Auftritt: Gong gespielt, der Boss ist für den Boss-Tod vorgemerkt")
	var battle: Battle = szene.battle
	var vorher: Dictionary = szene._snapshot_hp()
	for f in battle.enemies:
		f.hp = 0
	battle.is_over = true
	sfx._zuletzt.erase(&"level_up")
	sfx._zuletzt.erase(&"gegner_besiegt")
	sfx._zuletzt.erase(&"boss_tod")
	szene._bestaetigen_gesperrt_bis = 0
	var start := Time.get_ticks_msec()
	battle.battle_ended.emit(true)
	var fenster: CenterContainer = null
	for kind in szene.get_children():
		if kind is CenterContainer:
			fenster = kind
	_check(fenster != null and not fenster.visible and float(szene._ergebnis_verzug) > 1.0,
		"das Ergebnisfenster ist gebaut, bleibt aber bis zum Zerfall verborgen (%.2f s)" % float(szene._ergebnis_verzug))
	_check(gs.kampf_abschluss.is_valid() and (gs.current_run["defeated"] as Array).has(5),
		"der Abschluss steht sofort: Gegner als besiegt verbucht, Fenster-X sichert den Sieg")
	_check(party.all(func(held: Combatant) -> bool: return held.level > int(level_vorher[held]))
		and not sfx._zuletzt.has(&"level_up"),
		"die Helden sind aufgestiegen, der Level-Up-Klang wartet auf das Fenster")
	_aufstieg_pruefen(fenster, party, level_vorher)
	var sperre_anfang: int = szene._bestaetigen_gesperrt_bis
	# Wie die Rundenauflösung nach dem tödlichen Treffer: der Boss bekommt
	# weder den gewöhnlichen Besiegt-Klang noch die Rauchwolke.
	var effekte_vorher: int = buehne.effekte.get_child_count()
	szene._animate_hp_changes(vorher)
	# Ein Zerplatzen sind gut 30 Teile (Brocken, Rauch, Funken, Welle); zwei wären über 60.
	var teile: int = buehne.effekte.get_child_count() - effekte_vorher
	_check(teile >= 30 and teile < 55,
		"nur der Begleiter zerplatzt (%d Teile) — der Boss hat seine eigene Inszenierung" % teile)
	await create_timer(0.6).timeout
	_check(sfx._zuletzt.has(&"boss_tod") and not fenster.visible and (buehne._eintraege[boss]["fig"] as Node3D).visible,
		"gut eine halbe Sekunde später: Boss-Tod-Klang gespielt, der Boss wankt noch, kein Fenster")
	_check(root.gui_get_focus_owner() == null, "solange hält nichts den Tastatur-Fokus")
	while not fenster.visible and Time.get_ticks_msec() - start < 6000:
		await process_frame
	var dauer := (Time.get_ticks_msec() - start) / 1000.0
	_check(fenster.visible and dauer >= 1.5 and buehne.boss_tod_rest() == 0.0
		and not (buehne._eintraege[boss]["fig"] as Node3D).visible,
		"das Fenster erscheint, sobald der Boss zerfallen ist (%.1f s)" % dauer)
	_check(int(szene._bestaetigen_gesperrt_bis) > sperre_anfang
		and int(szene._bestaetigen_gesperrt_bis) >= Time.get_ticks_msec() + int(szene.BESTAETIGEN_SPERRE_MS) - 100,
		"mit dem Fenster beginnt die kurze Sperre der Bestätigen-Taste neu")
	var blitze: Array = szene.get_children().filter(func(k: Node) -> bool:
		return k is ColorRect and k.get_index() < fenster.get_index())
	var auf_karten: bool = blitze.size() == party.size()
	for i in mini(blitze.size(), party.size()):
		auf_karten = auf_karten and (blitze[i] as ColorRect).get_global_rect().is_equal_approx(
			(szene._panels[party[i]]["root"] as Control).get_global_rect())
	_check(sfx._zuletzt.has(&"level_up") and auf_karten,
		"Level-Up: Klang gespielt, die Karte jedes aufgestiegenen Helden leuchtet unter dem Fenster auf (%d)" % blitze.size())
	await _bilder(2)
	var fokus := root.gui_get_focus_owner()
	_check(fokus is Button and fenster.is_ancestor_of(fokus), "Fokus im Ergebnisfenster")
	szene.queue_free()
	gs.pending_battle = {}
	gs.clear_run()
	await _bilder(2)


## Level-Seite des Sieg-Fensters: je Held, was der Aufstieg bringt, und darunter
## jede Zeile neuer Klötze nur einmal.
func _aufstieg_pruefen(fenster: Node, party: Array[Combatant], level_vorher: Dictionary) -> void:
	var texte := _label_texte(fenster)
	var fehlt: Array[String] = []
	var kloetze := {}
	for held in party:
		var vorher := int(level_vorher[held])
		var zeile := "%s erreicht Level %d!\n+%d Statuspunkte · +%d Skillpunkte (Waffen-Training) · HP und MP voll" % [
			held.display_name, held.level, held.stat_points,
			Combatant.skill_punkte_bis(held.level) - Combatant.skill_punkte_bis(vorher)]
		if texte.count(zeile) != 1:
			fehlt.append(zeile)
		if held.hp != held.max_hp or held.mp != held.max_mp:
			fehlt.append("%s ist nicht voll" % held.display_name)
		kloetze[BlockLibrary.aufstieg_text(vorher, held.level, held.rebirths)] = true
	kloetze.erase("")
	_check(fehlt.is_empty(), "Level-Up: jeder Held mit Punkten, Waffen-Training und „HP und MP voll“ %s" % [fehlt])
	var zeilen := texte.filter(func(t: String) -> bool: return t.contains("in der Werkstatt (Taste"))
	_check(zeilen.size() == kloetze.size() and kloetze.size() < party.size(),
		"neue Klötze: %d Zeilen für %d Helden %s" % [zeilen.size(), party.size(), zeilen])
	var funde := fenster.find_children("*", "BeuteZeile", true, false).size()
	_check(texte.count("Anlegen im Inventar (Taste I)") == (1 if funde > 0 else 0),
		"„Anlegen im Inventar (Taste I)“ steht genau dann da, wenn es Funde gibt (%d)" % funde)


# --- Große Bosse (GrosseBosse) ----------------------------------------------------

## Boss-Regel zum Stellen: ein Zustand je Kämpfer. Sie merkt sich, ob ihr
## Rundenende noch während der Rundenauflösung der Kampfszene kam.
class Proberegel extends BossRegel:
	var zustaende := {}
	var szene: Node
	var enden: Array[bool] = []

	func anzeige(kaempfer: Combatant) -> Dictionary:
		return zustaende.get(kaempfer, {})

	func rundenende() -> void:
		enden.append(szene._resolving)


## Kampf gegen Boss-Körper dieser Gestalten; der erste trägt die ID. Statt der
## echten Regel gilt eine Proberegel. Ohne ID: gewöhnlicher Boss.
func _grosser_kampf(gs: Node, id: StringName, gestalten: Array[StringName]) -> Node:
	gs.first_time("kampf")  # das Hinweisfenster des ersten Kampfs ist hier nicht Thema
	gs.party = TestContent.make_party()
	gs.current_run = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var gegner: Array[Combatant] = []
	for gestalt in gestalten:
		var koerper := EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 1, rng)
		koerper.max_hp = 100000
		koerper.hp = koerper.max_hp
		koerper.is_boss = true
		koerper.boss_figur = gestalt
		gegner.append(koerper)
	if id != &"":
		gegner[0].grosser_boss = id
		gegner[0].display_name = GrosseBosse.anzeige_name(id)
	gs.pending_battle = {"enemy_id": -1, "is_boss": false, "enemies": gegner}
	var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
	root.add_child(szene)
	var regel := Proberegel.new()
	regel.verbinden(szene.battle, gegner[0])
	regel.szene = szene
	szene.battle.regel = regel
	return szene


## Höchstwert der Hitze-Leiste des Kettenschmieds.
func _hitze_max() -> int:
	var regel: Variant = GrosseBosse.regel_fuer(&"schmied")
	return regel.LEISTE


func _label_texte(knoten: Node) -> Array[String]:
	var texte: Array[String] = []
	for label in knoten.find_children("*", "Label", true, false):
		texte.append((label as Label).text)
	return texte


## Zustand der Boss-Regel an Boss und Held, ohne dass sich ein Feld verschiebt;
## dazu Tooltip, KI-Brücke und das Paket für Co-op-Gäste.
func _test_regelzeile(gs: Node) -> void:
	print("Kampfszene: Zustand einer Boss-Regel an Gegner und Held:")
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	var szene := _grosser_kampf(gs, &"schmied", [&"schmied"])
	var battle: Battle = szene.battle
	var regel: Proberegel = battle.regel
	var boss: Combatant = battle.enemies[0]
	var held: Combatant = battle.players[0]
	var schild: Dictionary = szene._panels[boss]["schild"]
	var karte: Dictionary = szene._panels[held]
	var zeile: Label = schild["regel"]
	var held_zeile: Label = karte["regel"]
	szene._refresh_all()
	await _bilder(4)
	var masse := func() -> Array:
		return [(szene._panels[boss]["root"] as Control).get_global_rect(), (schild["root"] as Control).get_global_rect(),
			(karte["spalte"] as Control).get_global_rect()]
	var vorher: Array = masse.call()
	_check(zeile.visible and zeile.text == "" and zeile.size.y > 0.0 and not held_zeile.visible,
		"ohne Zustand: am Boss eine leere Zeile mit eigenem Platz, am Helden keine")
	var hitze := {"art": &"hitze", "wert": 7, "max": _hitze_max(), "runden": 0, "warnung": false}
	var rachen := {"art": &"rachen_held", "wert": 15, "max": 0, "runden": 2, "warnung": true}
	regel.zustaende = {boss: hitze, held: rachen}
	szene._refresh_all()
	await _bilder(3)
	_check(zeile.text == GrosseBosse.anzeige_text(hitze) and zeile.text != ""
		and zeile.get_theme_color("font_color") == ui_theme.INFO, "am Boss steht „%s“" % zeile.text)
	_check(held_zeile.visible and held_zeile.text == GrosseBosse.anzeige_text(rachen)
		and held_zeile.get_theme_color("font_color") == ui_theme.ACHTUNG, "am Helden steht „%s“ in der Warnfarbe" % held_zeile.text)
	_check(masse.call() == vorher, "Gegnerfeld, Schild und Heldenkarte bleiben genau, wo sie waren")
	var kante: float = (karte["root"] as Control).global_position.y
	_check(absf(held_zeile.get_global_rect().end.y - kante) <= 1.0 and held_zeile.size.x > 0.0,
		"die Zeile des Helden sitzt auf dem oberen Kartenrand")
	hitze["warnung"] = true
	szene._refresh_all()
	_check(zeile.get_theme_color("font_color") == ui_theme.ACHTUNG, "mit Warnung in der Warnfarbe")
	_check(String(szene._enemy_tooltip(boss)).contains(GrosseBosse.regel_text(&"schmied")), "der Tooltip nennt die Regel")

	# KI-Brücke: derselbe Wortlaut, dazu Standfestigkeit und Aufladen.
	boss.charge_active = true
	boss.stand_max = 12
	boss.stand = 7
	# „Schwäche: 2“ steht nur da, wo die Regel den Verlust nicht selbst bestimmt.
	var falsch: Array[String] = []
	var eigene := 0
	for id: StringName in GrosseBosse.REIHE:
		battle.regel = GrosseBosse.regel_fuer(id)
		var eigen := FileAccess.get_file_as_string("res://scripts/combat/bossregeln/%s.gd" % id).contains("func stand_verlust(")
		eigene += 1 if eigen else 0
		var tipp := String(szene._enemy_tooltip(boss))
		if tipp.contains(Loc.pick("Schwäche: 2", "weakness: 2")) == eigen or not tipp.contains(Loc.pick("Bei 0 taumelt", "0 the boss staggers")):
			falsch.append(String(id))
	battle.regel = regel
	_check(falsch.is_empty() and eigene >= 1, "Tooltip: Standfestigkeit je Treffer nur ohne eigene Regel dafür (%d mit) %s" % [eigene, falsch])
	var ki = load("res://autoload/ki_bruecke.gd").new()
	var daten: Dictionary = ki._kampf_daten(szene)
	var feind: Dictionary = daten["gegner"][0]
	_check(feind.get("regel", "") == zeile.text and daten["helden"][0].get("regel", "") == held_zeile.text
		and daten["grosser_boss"]["titel"] == GrosseBosse.titel(&"schmied"), "KI-Brücke: Regelzustand an Boss und Held")
	_check(feind["standfestigkeit"] == "7/12" and not feind["taumelt"] and feind["laedt_auf"] and feind["lebt"],
		"KI-Brücke: Standfestigkeit %s, lädt auf" % feind["standfestigkeit"])
	ki.free()

	# Paket für Gäste: übersteht JSON (Kommazahlen, nur Kennungen und Zahlen).
	var netz: Dictionary = JSON.parse_string(JSON.stringify(szene._unit_data(boss, "e")))
	_check(netz["gboss"] == "schmied" and netz["bfig"] == "schmied" and kampf_ui.wahr(netz["laedt"])
		and GrosseBosse.anzeige_text(kampf_ui.regel_lesen(netz["regel"])) == zeile.text,
		"Gast-Paket: ID, Gestalt, Aufladen und Regelzustand")
	_check(kampf_ui.abwehr_texte(kampf_ui.abwehr_lesen(netz["abwehr"])) == szene.abwehr_werte(boss)
		and (szene._unit_data(held, "p")["abwehr"] as Dictionary).is_empty(), "Gast-Paket: Abwehr des Gegners in Zahlen")

	# Ein Zähler am toten Boss sähe aus, als käme er zurück.
	boss.hp = 0
	szene._refresh_all()
	_check(zeile.text == "" and szene._panels[boss]["root"].modulate == ui_theme.INAKTIV,
		"gefallener Boss: kein Zustand mehr, das Feld verblasst")
	boss.hp = boss.max_hp
	szene.queue_free()
	await _bilder(2)


## Zwillinge: Ein Körper fällt, sein Feld bleibt lesbar, er steht wieder auf.
## Die Boss-Inszenierung gibt es erst für den letzten.
func _test_wiederaufstehen(gs: Node) -> void:
	print("Kampfszene: zwei Boss-Körper, einer steht wieder auf:")
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	var szene := _grosser_kampf(gs, &"zwillinge", [&"zwillinge", &"zwilling_frost"])
	await _bilder(8)  # Boss-Auftritt: die Bühne kennt den Boss nach drei Bildern
	var battle: Battle = szene.battle
	var regel: Proberegel = battle.regel
	var glut: Combatant = battle.enemies[0]
	var frost: Combatant = battle.enemies[1]
	var buehne = szene._buehne
	var panel: Dictionary = szene._panels[frost]
	var schild: Dictionary = panel["schild"]
	var knopf: Button = panel["root"]
	_check(_label_texte(szene).count(GrosseBosse.titel(&"zwillinge")) == 1, "ein Banner für beide Körper")
	_check((schild["regel"] as Label).visible, "auch der zweite Körper hält Platz für die Regelzeile frei")
	_check(szene._zweiter_boss_koerper(frost) and not szene._zweiter_boss_koerper(glut)
		and String(szene._enemy_tooltip(frost)).contains(GrosseBosse.regel_text(&"zwillinge")),
		"der zweite Körper zählt nicht als eigener Boss, nennt aber die Regel")
	frost.hp = 0
	regel.zustaende = {frost: {"art": &"zwilling", "wert": 0, "max": 0, "runden": 1, "warnung": false}}
	szene._refresh_all()
	szene._set_enemy_buttons_enabled(true)
	_check((schild["regel"] as Label).text != "" and knopf.modulate == Color.WHITE
		and (schild["name"] as Control).modulate == ui_theme.INAKTIV and knopf.disabled,
		"gefallen: „%s“ bleibt hell, der Rest verblasst, kein Ziel" % (schild["regel"] as Label).text)
	_check(not buehne.stirbt_als_boss(frost), "kein Boss-Tod, solange der andere lebt")
	var ki = load("res://autoload/ki_bruecke.gd").new()
	var gegner: Array = ki._kampf_daten(szene)["gegner"]
	_check(gegner.size() == 2 and not gegner[1]["lebt"] and gegner[1]["hp_prozent"] == 0
		and gegner[1].get("regel", "") == (schild["regel"] as Label).text, "KI-Brücke meldet den Gefallenen samt Zustand")
	ki.free()
	frost.hp = 30000
	regel.zustaende = {}
	szene._refresh_all()
	szene._set_enemy_buttons_enabled(true)
	_check((schild["regel"] as Label).text == "" and (schild["name"] as Control).modulate == Color.WHITE
		and not knopf.disabled, "steht wieder auf: Feld hell, wieder als Ziel wählbar")
	glut.hp = 0
	frost.hp = 0
	_check(buehne.stirbt_als_boss(glut) or buehne.stirbt_als_boss(frost), "fallen beide, folgt der Boss-Tod")
	szene.queue_free()
	await _bilder(2)


## Das Rundenende einer Boss-Regel gehört in die Rundenauflösung: Danach darf
## sich vor der Befehlswahl nichts mehr ändern.
func _test_rundenende_der_regel(gs: Node) -> void:
	print("Kampfszene: Rundenende der Boss-Regel vor der Befehlsphase:")
	var szene := _grosser_kampf(gs, &"schmied", [&"schmied"])
	await _bilder(3)
	var regel: Proberegel = szene.battle.regel
	_alle_verteidigen(szene)
	var bereit: bool = await _runde_abwarten(szene)
	_check(bereit and szene.battle.round_number == 1 and regel.enden == [true],
		"genau ein Rundenende, noch während die Runde läuft (%s)" % [regel.enden])
	szene.queue_free()
	await _bilder(2)


## Auftritt mit Titel und Regel: Die Befehlsphase wartet auf ihn, ein frischer
## Druck überspringt ihn, und von selbst endet er nach höchstens 3,5 s Echtzeit.
func _test_grosser_auftritt(gs: Node) -> void:
	print("Kampfszene: Auftritt eines großen Bosses:")
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	for id in GrosseBosse.REIHE:
		var kontrast: float = kampf_ui.kontrast(kampf_ui.leitfarbe(id), ui_theme.KERBE)
		_check(kontrast >= 4.5, "%s: Name lesbar auf der dunklen Leiste (%.1f:1)" % [id, kontrast])
	var szene := _grosser_kampf(gs, &"schmied", [&"schmied"])
	_check(not szene._auftritt_laeuft and szene._active != null, "in Tests beginnt die Befehlsphase sofort")
	szene.queue_free()
	await _bilder(2)

	var blende: Node = root.get_node(^"Blende")
	var sofort_vorher: bool = blende.sofort
	blende.sofort = false
	var ki = load("res://autoload/ki_bruecke.gd").new()
	szene = _grosser_kampf(gs, &"schmied", [&"schmied"])
	await _bilder(4)
	var banner: Control = szene._auftritt_banner
	var texte := _label_texte(banner) if banner != null else ([] as Array[String])
	_check(texte.has(GrosseBosse.anzeige_name(&"schmied")) and texte.has(GrosseBosse.titel(&"schmied"))
		and texte.has(GrosseBosse.regel_text(&"schmied")) and texte.has(Loc.pick("[E] Weiter", "[E] Continue")),
		"das Banner nennt Name, Titel, Regel und die Taste")
	_check(szene._auftritt_laeuft and szene._active == null and szene._pending_local.is_empty()
		and not ki._kampf_wartet_auf_befehl(szene), "solange keine Befehlsphase, und die KI-Brücke ist nicht bereit")
	var gehalten := InputEventKey.new()
	for ereignis in InputMap.action_get_events(&"ui_accept"):
		if ereignis is InputEventKey:
			gehalten = ereignis.duplicate()
			break
	gehalten.pressed = true
	gehalten.echo = true
	Input.parse_input_event(gehalten)
	Input.flush_buffered_events()
	await _bilder(1)
	_check(szene._auftritt_laeuft, "eine schon gehaltene Taste beendet nichts")
	_tippen(&"ui_accept")
	var kopf := _kopf_text(szene)
	var offen: int = szene._pending_local.size()
	_check(not szene._auftritt_laeuft and szene._active != null and offen > 0 and ki._kampf_wartet_auf_befehl(szene),
		"Bestätigen beendet ihn, das Befehlsmenü ist offen")
	_tippen(&"ui_accept")
	await _bilder(2)
	_check(_kopf_text(szene) == kopf and szene._pending_local.size() == offen, "derselbe Druck wählt dort noch nichts")
	_check(not is_instance_valid(banner) and is_zero_approx(szene._buehne.rahmen_oben), "das Banner ist weg")
	ki.free()
	szene.queue_free()
	await _bilder(2)

	# Er bleibt, bis jemand drückt, auch lange und bei schnellem Kampftempo.
	szene = _grosser_kampf(gs, &"schmied", [&"schmied"])
	Engine.time_scale = 3.0
	await create_timer(6.0, true, false, true).timeout
	banner = szene._auftritt_banner
	var bild := root.get_visible_rect()
	_check(szene._auftritt_laeuft and szene._active == null and is_instance_valid(banner)
		and banner.get_children().all(func(l: Control) -> bool: return l.modulate.a == 1.0 and bild.encloses(l.get_global_rect())),
		"nach 6 s steht er noch, beide Leisten sind ganz im Bild")
	_tippen(&"ui_accept")
	await _bilder(2)
	_check(not szene._auftritt_laeuft and szene._active != null and not is_instance_valid(banner), "eine Taste beendet ihn")
	szene.queue_free()
	await _bilder(2)

	# Mit der KI-Brücke drückt niemand: Dort endet er nach seiner Frist.
	var bruecke: Node = load("res://autoload/ki_bruecke.gd").new()
	bruecke.name = "KiBruecke"
	root.add_child(bruecke)
	bruecke.aktiv = true
	szene = _grosser_kampf(gs, &"schmied", [&"schmied"])
	var start := Time.get_ticks_msec()
	while szene._auftritt_laeuft and Time.get_ticks_msec() - start < 8000:
		await process_frame
	var dauer := (Time.get_ticks_msec() - start) / 1000.0
	_check(szene._active != null and dauer >= 2.5 and dauer <= 4.5, "KI-Brücke: er endet nach %.1f s Echtzeit" % dauer)
	szene.queue_free()
	root.remove_child(bruecke)
	bruecke.free()
	await _bilder(2)
	Engine.time_scale = 1.0

	szene = _grosser_kampf(gs, &"", [&""])
	_check(not szene._auftritt_laeuft and szene._active != null, "gewöhnlicher Boss: Befehlsphase wie bisher sofort")
	szene.queue_free()
	await _bilder(2)
	blende.sofort = sofort_vorher


## Die Regel jedes großen Bosses und die Zeile mit der Taste passen in beiden
## Sprachen ins Bild; zwischen den Leisten bleibt der Boss zu sehen.
func _test_auftritt_passt() -> void:
	print("Kampfszene: Auftritt jedes großen Bosses im Bild:")
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	for groesse: Array in [FENSTER[0], FENSTER[6]]:
		_fenster(groesse[1], groesse[2])
		await _bilder(2)
		var bild := root.get_visible_rect()
		for sprache in ["de", "en"]:
			Loc.set_language(sprache)
			var flaeche := Control.new()
			flaeche.theme = ui_theme.get_theme()
			flaeche.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			root.add_child(flaeche)
			var banner_je := {}
			for id in GrosseBosse.REIHE:
				banner_je[id] = kampf_ui.grosser_auftritt(flaeche, id, null, true)
			await create_timer(kampf_ui.BANNER_REIN + 0.3, true, false, true).timeout
			var fehler: Array[String] = []
			var frei := bild.size.y
			for id in GrosseBosse.REIHE:
				var banner: Control = banner_je[id]
				var oben: Rect2 = (banner.get_child(0) as Control).get_global_rect()
				var unten: Rect2 = (banner.get_child(1) as Control).get_global_rect()
				frei = minf(frei, unten.position.y - oben.end.y)
				for label in banner.find_children("*", "Label", true, false):
					if not bild.encloses((label as Label).get_global_rect()):
						fehler.append("%s: %s" % [id, (label as Label).text.left(30)])
			flaeche.queue_free()
			_check(fehler.is_empty() and frei >= bild.size.y * 0.5,
				"%s, %s: alles im Bild, zwischen den Leisten bleiben %d von %d px %s"
				% [groesse[0], sprache, int(frei), int(bild.size.y), fehler])
	Loc.set_language("de")
	_fenster(FENSTER[0][1])
	await _bilder(2)


## Lexikon: Das Teil mit Wandel-Affix steht genau bei den Bossen, deren erster Sieg
## es gibt (GameState.ERSTSIEG_WANDEL), und mit der Ebene im Überblick.
func _test_lexikon_erstsieg(gs: Node) -> void:
	print("Lexikon: Belohnung des ersten Siegs:")
	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		var teil := Loc.pick("ein seltenes Teil mit Wandel-Affix", "a rare item with a transformation affix")
		var texte := {}
		var ueberblick := ""
		for eintrag in LexiconLibrary.all_entries():
			if eintrag["t_de"] == LexiconLibrary.TITEL_GROSSE_BOSSE:
				ueberblick = Loc.pick(eintrag["t_de"], eintrag["t_en"])
				for e in LexiconLibrary.entries(eintrag["cat"]):
					texte[e["title"]] = String(e["body"])
		var mit_teil := GrosseBosse.REIHE.filter(func(id: StringName) -> bool:
			return String(texte.get(GrosseBosse.anzeige_name(id), "")).contains(teil))
		_check(mit_teil == gs.ERSTSIEG_WANDEL and not mit_teil.is_empty()
			and String(texte.get(ueberblick, "")).contains(Loc.pick("auf Ebene 15 ", "on floor 15 ") + teil),
			"%s: das Teil steht bei %s und im Überblick" % [sprache, mit_teil])
	Loc.set_language("de")


## Co-op-Gast: alles zum großen Boss aus dem Paket des Hosts, in der eigenen
## Sprache. Fehlende oder falsche Felder stören nicht.
func _test_gast_grosser_boss() -> void:
	print("Co-op-Kampfansicht: großer Boss beim Gast:")
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	var szene = load("res://scenes/battle/coop_battle_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	szene._my_name = "Gastheld"
	var rachen := {"art": "rachen_held", "wert": 15.0, "max": 0.0, "runden": 2.0, "warnung": true}
	var hitze := {"art": "hitze", "wert": 7.0, "max": float(_hitze_max()), "runden": 0.0, "warnung": false}
	var held := {"id": 0.0, "side": "p", "name": "Gastheld", "hp": 50.0, "maxhp": 50.0, "mp": 9.0, "maxmp": 9.0,
		"alive": true, "regel": rachen}
	# Name in der anderen Sprache, wie von einem fremdsprachigen Host.
	var boss := {"id": 1.0, "side": "e", "name": GrosseBosse.BOSSE[&"schmied"]["name"][0 if Loc.language == "en" else 1],
		"hp": 400.0, "maxhp": 400.0, "alive": true, "boss": true, "arch": "aschekoloss", "gboss": "schmied",
		"bfig": "schmied", "laedt": true, "regel": hitze,
		"abwehr": {"hieb": 12.0, "tief": 4.0, "hoch": 12.0, "magie": 17.0, "arten": [1.0]}}
	szene._apply_state({"round": 1.0, "order": [1.0, 0.0], "active": 1.0, "units": [held, boss]})
	await _bilder(8)
	var schild: Dictionary = szene._panels[1]["schild"]
	var zeile: Label = schild["regel"]
	var held_zeile: Label = szene._panels[0]["regel"]
	_check((schild["name"] as Label).text == GrosseBosse.anzeige_name(&"schmied"), "Name des Bosses in der eigenen Sprache")
	_check(zeile.text == GrosseBosse.anzeige_text(hitze) and zeile.text != "" and held_zeile.visible
		and held_zeile.get_theme_color("font_color") == ui_theme.ACHTUNG,
		"Regelzeile am Boss („%s“) und am Helden („%s“)" % [zeile.text, held_zeile.text])
	_check((szene._panels[1]["status"] as Label).text.contains(kampf_ui.laedt_text()), "„%s“ am Boss" % kampf_ui.laedt_text())
	_check((schild["werte"] as Control).visible != kampf_ui.enge_hoehe(szene)
		and String(szene._panels[1]["root"].tooltip_text).contains(GrosseBosse.regel_text(&"schmied")),
		"Abwehrwerte im Schild, die Regel im Tooltip")
	_check(_label_texte(szene).has(GrosseBosse.titel(&"schmied")) and not szene._auftritt_laeuft,
		"Banner mit Titel; in Tests wartet nichts auf ihn")
	_check(String(szene._buehne._stil.get("boss_id", "")) == "schmied", "die Halle ist seine Arena")
	boss.merge({"gboss": 7.0, "bfig": null, "regel": "?", "laedt": 1.0, "abwehr": [1.0]}, true)
	held.erase("regel")
	szene._apply_state({"round": 1.0, "units": [held, boss]})
	_check(zeile.text == "" and held_zeile.text == ""
		and not (szene._panels[1]["status"] as Label).text.contains(kampf_ui.laedt_text()),
		"falsche und fehlende Felder: kein Zustand, kein Aufladen")
	szene.queue_free()
	await _bilder(2)

	# Zwillinge: Der eine steht auf, während der andere fällt, im selben Paket.
	szene = load("res://scenes/battle/coop_battle_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	szene._my_name = "Gastheld"
	var paket := func(glut_lebt: bool, frost_lebt: bool) -> Dictionary:
		var einheiten: Array = [held]
		for i in 2:
			var lebt: bool = [glut_lebt, frost_lebt][i]
			einheiten.append({"id": i + 1, "side": "e", "name": ["Glut", "Frost"][i], "hp": 40 if lebt else 0, "maxhp": 40,
				"alive": lebt, "boss": true, "arch": "wolf", "gboss": "zwillinge", "bfig": ["zwillinge", "zwilling_frost"][i],
				"regel": {} if lebt else {"art": "zwilling", "wert": 0.0, "max": 0.0, "runden": 1.0, "warnung": false}})
		return {"round": 1, "units": einheiten}
	szene._apply_state(paket.call(true, true))
	await _bilder(8)
	_check(_label_texte(szene).count(GrosseBosse.titel(&"zwillinge")) == 1, "Zwillinge: ein Banner")
	szene._apply_state(paket.call(true, false))
	var frost: Dictionary = szene._panels[2]
	_check(frost["root"].modulate == Color.WHITE and (frost["schild"]["regel"] as Label).text != ""
		and (frost["schild"]["name"] as Control).modulate == ui_theme.INAKTIV,
		"gefallen: „%s“ bleibt hell" % (frost["schild"]["regel"] as Label).text)
	szene._apply_state(paket.call(false, true))
	_check((frost["schild"]["name"] as Control).modulate == Color.WHITE and not szene._buehne.stirbt_als_boss(1),
		"er steht wieder, der andere fällt ohne Boss-Tod")
	szene._apply_state(paket.call(false, false))
	_check(szene._buehne.stirbt_als_boss(2), "liegt auch er, folgt der Boss-Tod")
	szene.queue_free()
	await _bilder(2)


# --- Schadensvorschau und Taumeln -------------------------------------------------

## Vorschau gegen echten Treffer ohne Krit: Boss-Beute und die Meisterschaften,
## die am Schaden drehen. Ohne die Meisterschaft (bzw. den Affix) nennt die
## Vorschau etwas anderes, der Fall prüft also wirklich seinen Faktor.
func _test_vorschau_trifft(gs: Node) -> void:
	print("Kampfszene: Schadensvorschau = echter Treffer (ohne Krit):")
	for fall: Array in [["Boss-Beute (Jäger)", &"schwert", &""], ["Schlächter", &"axt", &"axt"],
			["Schattentänzer", &"dolch", &"dolch"], ["Belagerer", &"armbrust", &"armbrust"]]:
		var party: Array[Combatant] = TestContent.make_party()
		var held: Combatant = party[0]
		held.stats.strength = 800
		var waffe := ItemLibrary.make_item(fall[1])
		if fall[2] == &"":
			waffe.affixes.append(ItemLibrary.get_affix(&"boss_schattenbestie_jagd"))
		held.equipment[Enums.EquipSlot.WEAPON] = waffe
		held.weapon_invest[fall[1]] = 100
		held.meisterschaft = fall[2]
		var szene := _menue_kampf(gs, party)
		await _bilder(2)
		var battle: Battle = szene.battle
		battle.crit_enabled = false
		var ziel: Combatant = battle.enemies[0]
		ziel.eigenheit = &""
		ziel.armor = 60
		ziel.max_hp = 1000000
		var fehler: Array[String] = []
		var gesehen: Array[String] = []
		for hieb: Skill in [null, _test_skill("Testhieb", [&"src_weapon"])]:
			ziel.hp = 400000  # unter der Hälfte
			held.mp = held.max_mp
			held.statuses.clear()
			var vorschau := int(szene._estimate_action(held, hieb, ziel)["schaden"])
			if fall[2] == &"":
				waffe.affixes.clear()
			held.meisterschaft = &""
			var ohne := int(szene._estimate_action(held, hieb, ziel)["schaden"])
			if fall[2] == &"":
				waffe.affixes.append(ItemLibrary.get_affix(&"boss_schattenbestie_jagd"))
			held.meisterschaft = fall[2]
			if hieb == null:
				battle.basic_attack(held, ziel)
			else:
				battle.use_skill(held, hieb, ziel)
			var echt := 400000 - ziel.hp
			gesehen.append("%d (ohne den Faktor %d)" % [vorschau, ohne])
			# Je Hieb rundet der Kampf für sich.
			if absi(vorschau - echt) > 2 or vorschau < ohne * 1.05:
				fehler.append("Vorschau %d, Treffer %d, ohne den Faktor %d" % [vorschau, echt, ohne])
		_check(fehler.is_empty(), "%s: Angriff und Skill %s %s" % [fall[0], gesehen, fehler])
		szene.queue_free()
		await _bilder(2)
	gs.pending_battle = {}


## Serienschlag: Jeder Treffer auf dasselbe Ziel ist stärker, auch über die Züge.
## Die Vorschau rechnet die Reihe mit, ohne sie weiterzuzählen.
func _test_vorschau_serie(gs: Node) -> void:
	print("Kampfszene: Schadensvorschau beim Serienschlag:")
	var party: Array[Combatant] = TestContent.make_party()
	var held: Combatant = party[0]
	held.stats.strength = 800
	held.max_mp = 9999
	held.equipment[Enums.EquipSlot.WEAPON] = ItemLibrary.make_item(&"dolch")
	var szene := _menue_kampf(gs, party)
	await _bilder(2)
	var battle: Battle = szene.battle
	battle.crit_enabled = false
	var ziel: Combatant = battle.enemies[0]
	ziel.eigenheit = &""
	ziel.armor = 60
	ziel.max_hp = 1000000
	var serie := _test_skill("Serie", [&"src_weapon", &"tech_serienschlag"])
	var werte: Array[int] = []
	var fehler: Array[String] = []
	for zug in 7:
		ziel.hp = 400000
		held.mp = held.max_mp
		held.statuses.clear()
		szene._estimate_action(held, serie, ziel)  # zweimal fragen ändert nichts
		var vorschau := int(szene._estimate_action(held, serie, ziel)["schaden"])
		battle.use_skill(held, serie, ziel)
		werte.append(vorschau)
		if absi(vorschau - (400000 - ziel.hp)) > 5:  # je Hieb rundet der Kampf für sich
			fehler.append("Zug %d: Vorschau %d, Treffer %d" % [zug + 1, vorschau, 400000 - ziel.hp])
	_check(fehler.is_empty() and werte[1] > werte[0] * 1.8 and werte[6] == werte[5],
		"Serienschlag: Vorschau = Treffer in sieben Zügen %s %s" % [werte, fehler])
	szene.queue_free()
	await _bilder(2)
	gs.pending_battle = {}


## Zufalls- und Wechselziel: Steht nur noch ein Gegner, gehen alle Treffer auf
## ihn, und die Vorschau zählt sie alle. Bei mehreren ist nur einer sicher.
func _test_vorschau_letztes_ziel(gs: Node) -> void:
	print("Kampfszene: Schadensvorschau bei Zufalls- und Wechselziel:")
	var party: Array[Combatant] = TestContent.make_party()
	var held: Combatant = party[0]
	held.innate_spell_damage = 900
	var szene := _menue_kampf(gs, party)
	await _bilder(3)
	var battle: Battle = szene.battle
	battle.crit_enabled = false
	var gegner: Array[Combatant] = battle.enemies
	held.peak_level = 60
	held.max_mp = 9999
	var fest := _test_skill("Fest", [&"src_spell", &"mod_treffer"])
	var fest_viele := int(szene._estimate_action(held, fest, gegner[2])["schaden"])
	for klotz: StringName in [&"mod_ziel_zufall", &"mod_ziel_wechsel"]:
		var streu := _test_skill("Streu", [&"src_spell", klotz, &"mod_treffer"])
		for wolf in gegner:
			wolf.hp = wolf.max_hp
		var viele := int(szene._estimate_action(held, streu, gegner[2])["schaden"])
		for i in 2:
			gegner[i].hp = 0
		var allein := int(szene._estimate_action(held, streu, gegner[2])["schaden"])
		var hp := gegner[2].hp
		held.mp = held.max_mp
		_check(streu.treffer() > 1 and absi(allein - viele * streu.treffer()) <= 3, "%s: gegen drei %d, gegen den letzten %d (%d Treffer)"
			% [klotz, viele, allein, streu.treffer()])
		_check(battle.use_skill(held, streu, gegner[2]) and absi(hp - gegner[2].hp - allein) <= 3,
			"%s: der Kampf macht am letzten Gegner %d %s" % [klotz, hp - gegner[2].hp, streu.fehler(held)])
	_check(fest_viele > 0 and int(szene._estimate_action(held, fest, gegner[2])["schaden"]) == fest_viele,
		"festes Ziel: immer alle Treffer (%d)" % fest_viele)
	szene.queue_free()
	gs.pending_battle = {}
	await _bilder(2)


## Ein verbundener Gast im Autoload Net, ohne Leitung: nur sein Held.
func _gast_melden(szene: Node, held: Combatant, peer := 77) -> void:
	root.get_node(^"Net")._guests[peer] = {"name": held.display_name, "hero": held, "peer": null}
	szene._coop_fighters = [peer]
	szene._awaiting_remote = {held: peer}


## Co-op: Der Gast sieht in seiner Zielwahl dieselbe Schadensvorschau wie der
## Host. Der rechnet sie, der Gast baut nur den Text.
func _test_gast_vorschau(gs: Node) -> void:
	print("Co-op-Kampfansicht: Schadensvorschau des Gasts:")
	var netz: Node = root.get_node(^"Net")
	for id: StringName in [&"", &"torwaechter"]:
		var party: Array[Combatant] = TestContent.make_party()
		var szene: Node = _menue_kampf(gs, party) if id == &"" else _boss_kampf(gs, id)
		await _bilder(4)
		var battle: Battle = szene.battle
		var held: Combatant = battle.players[0]
		held.peak_level = 20
		held.innate_spell_damage = 500
		held.skills = [_test_skill("Testhieb", [&"src_weapon"]), _test_skill("Testfeuer", [&"src_spell", &"elem_fire"]),
			_test_skill("Testwasser", [&"src_spell", &"elem_water"])]
		held.mp = held.max_mp
		var gast = await _gast_dazu(szene)
		await _bilder(8)
		_gast_melden(szene, held)
		var masse := func() -> Array:
			return gast._panels.values().map(func(p: Dictionary) -> Rect2: return (p["root"] as Control).get_global_rect())
		var verrutscht: Array[String] = []
		for index in [-1, 1, 2]:
			var skill: Skill = null if index < 0 else held.skills[index]
			for sprache in ["de", "en"]:
				Loc.set_language(sprache)
				szene._active = held
				szene._begin_target_selection(skill)
				gast._show_enemy_targets({"kind": "attack"} if index < 0 else {"kind": "skill", "skill": index})
				var paket: Dictionary = JSON.parse_string(JSON.stringify(szene._vorschau_paket(held, index)))
				await _bilder(4)
				var vorher: Array = masse.call()
				gast._on_net_message(0, "vorschau", paket)
				await _bilder(4)
				if masse.call() != vorher:
					verrutscht.append("%s statt %s" % [masse.call(), vorher])
				var fehler: Array[String] = []
				var texte: Array[String] = []
				for gegner in battle.enemies:
					var beim_host: Label = szene._panels[gegner]["preview"]
					var beim_gast: Label = gast._panels[int(szene._net_ids[gegner])]["preview"]
					texte.append(beim_gast.text)
					if beim_gast.text.is_empty() or beim_gast.text != beim_host.text or beim_gast.modulate != beim_host.modulate:
						fehler.append("%s statt %s" % [beim_gast.text, beim_host.text])
					elif not root.get_visible_rect().encloses(beim_gast.get_global_rect()):
						fehler.append("%s nicht im Bild" % beim_gast.text)
				_check(fehler.is_empty(), "%s, %s: wie beim Host %s %s" % [
					"Angriff" if skill == null else skill.display_name, sprache, texte, fehler])
			Loc.set_language("de")
		_check(verrutscht.is_empty(), "die Antwort des Hosts verschiebt kein Feld %s" % [verrutscht])
		# Schluss der Zielwahl: weg. Danach kommt eine verspätete Antwort an.
		var leer := func() -> bool:
			return gast._panels.values().all(func(p: Dictionary) -> bool:
				return not p.has("preview") or (p["preview"] as Label).text.is_empty())
		(load("res://scripts/ui/kampf_ui.gd").zurueck_knopf(gast._action_box) as Button).pressed.emit()
		await _bilder(2)
		_check(leer.call(), "Zurück: keine Vorschau mehr")
		var spaet: Dictionary = JSON.parse_string(JSON.stringify(szene._vorschau_paket(held, -1)))
		gast._on_net_message(0, "vorschau", spaet)
		_check(leer.call(), "eine verspätete Antwort zeigt nichts")
		gast._show_enemy_targets({"kind": "skill", "skill": 1})
		gast._on_net_message(0, "vorschau", spaet)
		_check(leer.call(), "die Antwort zu einer anderen Wahl auch nicht")
		# Unsinn aus dem Netz.
		var ziel_id := int(szene._net_ids[battle.enemies[0]])
		for unsinn: Variant in [null, 5.0, "x", [], [null, 1.0, "x", {}, {"id": "a"}, {"id": 999.0}, {"id": null, "schaden": 5.0}]]:
			gast._on_net_message(0, "vorschau", {"skill": 1.0, "ziele": unsinn})
			gast._on_net_message(0, "vorschau", {"skill": unsinn, "ziele": [{"id": ziel_id, "schaden": 5.0}]})
			gast._on_net_message(0, "vorschau", {"ziele": unsinn})
		_check(leer.call(), "kaputte Nachrichten: keine Vorschau, kein Absturz")
		for unsinn: Variant in [null, "x", [], {"a": 1.0}, [null, [], ["brand"], ["brand", "x", 1.0], {"brand": 3.0}, ["unbekannt", 4.0]]]:
			gast._on_net_message(0, "vorschau", {"skill": 1.0, "ziele": [{"id": float(ziel_id), "schaden": 12.0,
				"teile": unsinn, "effective": unsinn}]})
		_check((gast._panels[ziel_id]["preview"] as Label).text == Loc.pick("≈%d Schaden", "≈%d damage") % 12,
			"unlesbare Teile fallen weg, der Schaden bleibt („%s“)" % (gast._panels[ziel_id]["preview"] as Label).text)
		# Anfragen an den Host: was es nicht gibt, bekommt keine Antwort.
		held.skills.append(Skill.new())
		_check([-2, -9, 99, 3].all(func(i: int) -> bool: return (szene._vorschau_paket(held, i) as Dictionary).is_empty()),
			"Host: keine Antwort zu Skills, die es nicht gibt oder die ungültig sind")
		for daten: Dictionary in [{}, {"skill": -1}, {"skill": 99}]:
			szene._on_net_message(77, "cmd_vorschau", daten)
			szene._on_net_message(78, "cmd_vorschau", daten)
		_check(szene._awaiting_remote == {held: 77} and szene._plans.is_empty(), "eine Anfrage ist noch keine Wahl")
		netz._guests.erase(77)
		gast.queue_free()
		szene._coop_fighters = []
		szene._awaiting_remote = {}
		szene.queue_free()
		await _bilder(2)
	gs.pending_battle = {}


## Text der Standfestigkeits-Leiste eines Boss-Schilds.
func _leiste(schild: Dictionary) -> String:
	return ((schild["stand"] as Control).get_child(0) as Label).text


## Die Leiste nennt den Faktor, der im Taumeln wirklich gilt, samt Kampfregel,
## beim Host wie beim Gast; was am Angreifer hängt, gehört nicht dazu.
func _test_taumel_faktor(gs: Node) -> void:
	print("Kampfszene: Schadensfaktor in der Leiste eines taumelnden Bosses:")
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	var soll := {&"glocke": "12", &"wurm": "5", &"schmied": "5,4", &"hirsch": "3", &"koenig": "3", &"wurzel": "3",
		&"zwillinge": "3", &"weberin": "3"}
	for id in GrosseBosse.REIHE:
		var szene := _boss_kampf(gs, id)
		await _bilder(3)
		var battle: Battle = szene.battle
		var boss := battle.enemies[0]
		var zeilen: Array[String] = []
		battle.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
		battle.stand_senken(boss, boss.stand)
		_check(zeilen.any(func(z: String) -> bool: return z.contains("ist gebrochen"))
			and not zeilen.any(func(z: String) -> bool: return z.contains("ist gebrochen") and z.contains("-fachen")),
			"%s: der Bruch nennt keinen Faktor, der erst später feststeht" % id)
		var regel: Variant = battle.regel
		match id:
			&"glocke":
				regel._schlaege = 4
			&"wurm":
				regel._bonus_runde = boss.taumel_bis
			&"schmied":
				regel._hitze = 8
			&"hirsch":
				regel._traeger = battle.players[0]
				regel._stufe = 5
		szene._refresh_all()
		var gast = await _gast_dazu(szene)
		await _bilder(2)
		# Der Faktor, mit dem die Schadensvorschau eines unbeteiligten Helden rechnet.
		var gilt: float = battle.stand_faktor(boss, true) * battle.regel.schaden_faktor(battle.players[1], boss, true)
		var text := _leiste(szene._panels[boss]["schild"])
		var gast_text := _leiste(gast._panels[int(szene._net_ids[boss])]["schild"])
		var zahl := text.get_slice("×", 1)
		_check(text.begins_with("TAUMELT") and is_equal_approx(zahl.replace(",", ".").to_float(), snappedf(gilt, 0.01))
			and (not soll.has(id) or soll[id] == zahl) and gast_text == text, "%s: „%s“, beim Gast „%s“" % [id, text, gast_text])
		if id == &"glocke":
			# In der Taumel-Runde, danach am Rundenende: Die Regel zählt schon neu,
			# die Leiste bleibt bis zur Befehlsphase stehen.
			szene._resolving = true
			battle.round_number = boss.taumel_bis
			szene._active = battle.players[0]
			szene._refresh_all()
			var im_zug := _leiste(szene._panels[boss]["schild"])
			regel._schlaege = 0
			szene._active = null
			szene._refresh_all()
			_check(im_zug == text and _leiste(szene._panels[boss]["schild"]) == text,
				"in der Runde und bis zur Befehlsphase dieselbe Zahl")
			# Felder, die ein Gast nicht lesen kann.
			var paket := _paket(szene)
			var falsch: Array[String] = []
			for unsinn: Variant in [null, "x", {}, -4.0, 0.0, INF, NAN]:
				for einheit: Dictionary in paket["units"]:
					einheit["taumel_faktor"] = unsinn
				gast._apply_state(paket)
				falsch.append(_leiste(gast._panels[int(szene._net_ids[boss])]["schild"]).get_slice("×", 1))
			_check(falsch.all(func(z: String) -> bool: return z == "3"), "Gast: ohne lesbaren Faktor der übliche %s" % [falsch])
			szene._resolving = false
		gast.queue_free()
		szene.queue_free()
		await _bilder(2)
	# Gewöhnlicher Boss: Hier steht der Faktor beim Bruch fest.
	var szene := _grosser_kampf(gs, &"", [&""])
	await _bilder(3)
	var kampf: Battle = szene.battle
	kampf.regel = null
	var wolf := kampf.enemies[0]
	wolf.stand_max = 12
	wolf.stand = 12
	var log_zeilen: Array[String] = []
	kampf.log_line.connect(func(zeile: String) -> void: log_zeilen.append(zeile))
	kampf.stand_senken(wolf, 12)
	szene._refresh_all()
	_check(log_zeilen.size() == 1 and log_zeilen[0].contains("3-fachen Schaden")
		and _leiste(szene._panels[wolf]["schild"]) == "TAUMELT · Schaden ×3", "gewöhnlicher Boss: „%s“" % [log_zeilen])
	_check(is_equal_approx(kampf_ui.taumel_faktor_lesen(2), 2.0), "auch ganze Zahlen aus dem Netz gelten")
	szene.queue_free()
	gs.pending_battle = {}
	await _bilder(2)


## Breite des Texts gegen den Platz seines Felds ("" = passt).
func _zu_breit(feld: Label) -> String:
	var breite := feld.get_theme_font(&"font").get_string_size(feld.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		feld.get_theme_font_size(&"font_size")).x
	return "" if breite <= feld.size.x + 0.5 else "„%s“ %d von %d px" % [feld.text, ceili(breite), int(feld.size.x)]


## Jeder Regelzustand und die Leiste passen ungekürzt in ihre Felder: bei
## vier Gegnern, allen Fenstergrößen, in beiden Sprachen, bei Host und Gast.
func _test_anzeigen_passen(gs: Node) -> void:
	print("Kampfszene: Zustände der Boss-Regeln passen in ihre Felder:")
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	# Wer welchen Zustand trägt; ohne Eintrag der Boss. Höchste Werte.
	var traeger := {&"rachen_held": "held", &"irrlicht": "held", &"kokon": "klein"}
	var werte := {&"ebbe": [0, 0], &"flut": [0, 0], &"hofstaat": [3, 3], &"hitze": [_hitze_max(), _hitze_max()], &"rachen_held": [35, 0],
		&"rachen_bruch": [5, 0], &"schlag": [4, 4], &"dornen": [0, 1234550], &"irrlicht": [5, 5], &"schildarm": [50, 100],
		&"offen": [2, 0]}
	for f: Array in FENSTER:
		_fenster(f[1], f[2])
		var fehler: Array[String] = []
		var enge: Array[String] = []
		for id: StringName in [&"wurzel", &"weberin"]:
			var szene := _boss_kampf(gs, id)
			await _bilder(3)
			var battle: Battle = szene.battle
			var regel: Variant = battle.regel
			while battle.enemies.size() < 4:
				var dazu: Combatant = regel._kokon_bauen() if id == &"weberin" \
					else EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 5, battle.rng)
				if not battle.regel_gegner_dazu(dazu):
					break
			var gast = await _gast_dazu(szene)
			await _bilder(6)
			var boss := battle.enemies[0]
			for sprache in ["de", "en"]:
				Loc.set_language(sprache)
				for ansicht: Array in [["Host", szene, boss, battle.enemies[1], battle.players[0]], ["Gast", gast,
						int(szene._net_ids[boss]), int(szene._net_ids[battle.enemies[1]]), int(szene._net_ids[battle.players[0]])]]:
					var panels: Dictionary = ansicht[1]._panels
					for art: StringName in GrosseBosse.ANZEIGEN:
						var wo: String = traeger.get(art, "boss")
						if wo == "klein" and id != &"weberin":
							continue
						var ziel: Dictionary = panels[ansicht[4]] if wo == "held" \
							else panels[ansicht[2 if wo == "boss" else 3]]["schild"]
						var zahlen: Array = werte.get(art, [0, 0])
						kampf_ui.regel_zeigen(ziel, {"art": art, "wert": zahlen[0], "max": zahlen[1], "runden": 3, "warnung": true})
						await _bilder(1)
						var passt := _zu_breit(ziel["regel"])
						if passt.is_empty() and not root.get_visible_rect().encloses((ziel["regel"] as Label).get_global_rect()):
							passt = "„%s“ nicht im Bild" % (ziel["regel"] as Label).text
						if not passt.is_empty():
							fehler.append("%s %s: %s" % [ansicht[0], sprache, passt])
					var schild: Dictionary = panels[ansicht[2]]["schild"]
					for faktor: float in [12.0, 2.25, 10.5]:
						kampf_ui.stand_zeigen(schild, 0, 12, true, faktor)
						await _bilder(1)
						var passt := _zu_breit((schild["stand"] as Control).get_child(0))
						if not passt.is_empty():
							fehler.append("%s %s: %s" % [ansicht[0], sprache, passt])
					enge.append("%s %d px" % [ansicht[0], int((schild["regel"] as Label).size.x)])
			Loc.set_language("de")
			gast.queue_free()
			szene.queue_free()
			await _bilder(2)
		_check(fehler.is_empty(), "%s: ungekürzt %s %s" % [f[0], enge, fehler])
	_fenster(FENSTER[0][1])
	gs.pending_battle = {}
	await _bilder(2)


## Tooltip jedes großen Bosses samt Kampfregel: Er passt ins Bild, auch bei
## großer Oberfläche und in beiden Sprachen.
func _test_tooltip_passt(gs: Node) -> void:
	print("Kampfszene: Tooltip jedes großen Bosses passt ins Bild:")
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	var tafel := PanelContainer.new()
	tafel.theme = ui_theme.get_theme()
	tafel.add_theme_stylebox_override("panel", ui_theme.get_theme().get_stylebox("panel", "TooltipPanel"))
	root.add_child(tafel)
	for f: Array in [FENSTER[0], FENSTER[6]]:
		_fenster(f[1], f[2])
		var fehler: Array[String] = []
		var hoechster := 0.0
		for id in GrosseBosse.REIHE:
			var szene := _boss_kampf(gs, id)
			await _bilder(2)
			for sprache in ["de", "en"]:
				Loc.set_language(sprache)
				var label := Label.new()
				label.theme_type_variation = &"TooltipLabel"
				label.text = szene._enemy_tooltip(szene.battle.enemies[0])
				tafel.add_child(label)
				tafel.reset_size()
				await _bilder(1)
				hoechster = maxf(hoechster, tafel.size.y)
				if tafel.size.y > root.get_visible_rect().size.y or tafel.size.x > root.get_visible_rect().size.x:
					fehler.append("%s %s: %s" % [id, sprache, tafel.size])
				tafel.remove_child(label)
				label.free()
			Loc.set_language("de")
			szene.queue_free()
			await _bilder(2)
		_check(fehler.is_empty(), "%s: höchstens %d von %d px hoch %s" % [f[0], int(hoechster),
			int(root.get_visible_rect().size.y), fehler])
	tafel.queue_free()
	_fenster(FENSTER[0][1])
	gs.pending_battle = {}
	await _bilder(2)


## Ein echter großer Boss mit seiner Regel und seinen Mitkämpfern.
func _boss_kampf(gs: Node, id: StringName) -> Node:
	gs.first_time("kampf")
	gs.party = TestContent.make_party()
	gs.current_run = {}
	var ebene := int(GrosseBosse.BOSSE[id]["ebene"])
	var karte := HauptDungeon.karte_fuer(ebene)
	var rng := RandomNumberGenerator.new()
	rng.seed = EnemyFactory.encounter_seed(karte, ebene, -1)
	gs.pending_battle = {"enemy_id": -1, "is_boss": false,
		"enemies": EnemyFactory.make_encounter(karte, rng, true, ebene)}
	var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
	root.add_child(szene)
	return szene


## Fenstergrößen (Bildpunkte) und Oberflächen-Größe der Optionen.
const FENSTER := [["1280×720", Vector2i(1280, 720), 1.0], ["1920×1080", Vector2i(1920, 1080), 1.0],
	["1152×648", Vector2i(1152, 648), 1.0], ["1280×800", Vector2i(1280, 800), 1.0],
	["1024×768", Vector2i(1024, 768), 1.0], ["2560×1080", Vector2i(2560, 1080), 1.0],
	["1280×720 mit 130 %", Vector2i(1280, 720), 1.3], ["1024×768 mit 130 %", Vector2i(1024, 768), 1.3]]


func _fenster(groesse: Vector2i, oberflaeche := 1.0) -> void:
	root.size = groesse
	root.content_scale_factor = oberflaeche


## Eine Boss-Gestalt in Ruhe an ihrem Platz, alle Eckpunkte ins Bild
## projiziert: {"r": Rechteck, "fuss": Bild-x des Fußpunkts}. figur: frisch
## gebaut, wird freigegeben.
func _ruhe_lage(buehne: Variant, schluessel: Variant, figur: Node3D) -> Dictionary:
	var kamera: Camera3D = buehne._kamera
	kamera.h_offset = 0.0  # Beben des Auftritts
	kamera.v_offset = 0.0
	var e: Dictionary = buehne._eintraege[schluessel]
	var ph: Control = e["ph"]
	var mitte := ph.get_global_transform() * (ph.size * 0.5)
	var grund: Array = buehne._grund_skala(e, e["fig"], Rect2(mitte - ph.size * 0.5, ph.size), false, buehne._wuchs)
	var punkte := BossBau.eckpunkte(figur)
	if grund.is_empty() or punkte.is_empty():
		figur.free()
		return {"r": Rect2(), "fuss": -1.0}
	var boden: Vector3 = grund[0]
	var stand: Basis = buehne._ruhe_basis(e, figur, boden, float(grund[1]) * float(e["breite_faktor"]))
	figur.free()
	var r := Rect2(kamera.unproject_position(boden + stand * punkte[0]), Vector2.ZERO)
	for p in punkte:
		r = r.expand(kamera.unproject_position(boden + stand * p))
	return {"r": r, "fuss": kamera.unproject_position(boden).x}


## Gegner, wie sie im Bild von links nach rechts stehen.
func _von_links(szene: Node) -> Array[Combatant]:
	var liste: Array[Combatant] = []
	liste.assign(szene._enemy_buttons.keys())
	liste.sort_custom(func(a: Combatant, b: Combatant) -> bool:
		return (szene._enemy_buttons[a] as Control).global_position.x < (szene._enemy_buttons[b] as Control).global_position.x)
	return liste


## Verstöße gegen die Sitzordnung eines großen Bosses (leer = alles richtig):
## Boss in der Bildmitte und vorn in battle.enemies, jede Figur über ihrem
## Feld, Zielreihenfolge wie im Bild, Begleiter-Gestalten gut halb so hoch.
## grenzen: Anteil am Boss, Höhe von/bis und Breite bis.
func _platz_fehler(szene: Node, links: int, rechts: int, grenzen := Vector3(0.2, 0.55, 0.6)) -> Array[String]:
	var fehler: Array[String] = []
	var gegner: Array[Combatant] = szene.battle.enemies
	var boss := gegner[0]
	var reihe := _von_links(szene)
	if reihe.size() != gegner.size() or szene._gegner_von_links() != reihe:
		fehler.append("Zielreihenfolge anders als im Bild")
	if not boss.is_boss or reihe.find(boss) != links or reihe.size() - 1 - reihe.find(boss) != rechts:
		fehler.append("Boss an Stelle %d von %d" % [reihe.find(boss) + 1, reihe.size()])
	var mitte := (szene._enemy_buttons[boss] as Control).get_global_rect().get_center().x
	if absf(mitte - root.get_visible_rect().get_center().x) > 2.0:
		fehler.append("Boss-Feld bei %.0f px" % mitte)
	var boss_r: Rect2 = _ruhe_lage(szene._buehne, boss, FigurenBau.fuer_kaempfer(boss))["r"]
	for c in gegner:
		var feld := (szene._enemy_buttons[c] as Control)
		if not feld.is_ancestor_of(szene._buehne._eintraege[c]["ph"]):
			fehler.append("%s: Figur hängt an fremdem Feld" % c.display_name)
		if not c.boss_figur in BossBau.ARTEN:
			continue
		var lage := _ruhe_lage(szene._buehne, c, FigurenBau.fuer_kaempfer(c))
		var rand := feld.get_global_rect()
		if float(lage["fuss"]) < rand.position.x or float(lage["fuss"]) > rand.end.x:
			fehler.append("%s: Figur steht nicht über ihrem Feld" % c.display_name)
		var r: Rect2 = lage["r"]
		if c != boss and (r.size.y < boss_r.size.y * grenzen.x or r.size.y > boss_r.size.y * grenzen.y
				or r.size.x > boss_r.size.x * grenzen.z):
			fehler.append("%s: %.0f × %.0f px neben %.0f × %.0f px" % [c.display_name, r.size.x, r.size.y,
				boss_r.size.x, boss_r.size.y])
	return fehler


## Große Bosse stehen in der Mitte, Begleiter kleiner daneben, auch wenn mitten
## im Kampf welche kommen und gehen; beim Gast wie beim Host.
func _test_boss_platz(gs: Node) -> void:
	print("Kampfszene: Platz und Größe großer Bosse und ihrer Begleiter:")
	var szene := _boss_kampf(gs, &"torwaechter")
	await _bilder(8)
	var fehler := _platz_fehler(szene, 1, 1)
	_check(fehler.is_empty(), "Torwächter in der Mitte, Arme höchstens gut halb so groß %s" % [fehler])
	var reihe := _von_links(szene)
	var gestalten := reihe.map(func(c: Combatant) -> StringName: return c.boss_figur)
	_check(gestalten == [&"schildarm", &"torwaechter", &"schlagarm"], "Schildarm links, Schlagarm rechts %s" % [gestalten])
	# Tasten: links beginnen, mit „rechts“ von Feld zu Feld.
	var held: Combatant = szene._active
	szene._begin_target_selection(null)
	await _bilder(2)
	var folge: Array = []
	var knopf := root.gui_get_focus_owner()
	for i in reihe.size():
		folge.append(szene._enemy_buttons.find_key(knopf))
		if knopf != null:
			knopf = knopf.find_valid_focus_neighbor(SIDE_RIGHT)
	_check(folge == reihe, "Zielwahl mit Tasten von links nach rechts")
	(szene._enemy_buttons[reihe[2]] as Button).pressed.emit()
	_check(szene._plans.has(held) and szene._plans[held].get("target") == reihe[2], "ein Klick wählt den Gegner des Felds")

	# Gast: dieselbe Reihe aus dem Paket des Hosts.
	var gast = await _gast_dazu(szene)
	await _bilder(8)
	var ids := reihe.map(func(c: Combatant) -> int: return int(szene._net_ids[c]))
	var gast_ids: Array = ids.duplicate()
	gast_ids.sort_custom(func(a: int, b: int) -> bool:
		return (gast._panels[a]["root"] as Control).global_position.x < (gast._panels[b]["root"] as Control).global_position.x)
	_check(gast_ids == ids and gast._ziel_reihenfolge("e") == ids, "Gast: dieselbe Reihe und Zielliste %s" % [gast_ids])
	var groessen: Array[Rect2] = []
	for i in ids.size():
		groessen.append(_ruhe_lage(gast._buehne, ids[i], FigurenBau.fuer_kaempfer(reihe[i]))["r"])
	_check(groessen[0].size.y <= groessen[1].size.y * 0.55 and groessen[2].size.y <= groessen[1].size.y * 0.55
		and absf((gast._panels[ids[1]]["root"] as Control).get_global_rect().get_center().x
		- root.get_visible_rect().get_center().x) <= 2.0, "Gast: Körper in der Mitte und klar größer")
	gast.queue_free()
	szene.queue_free()
	await _bilder(2)

	# Diener kommen und gehen, der König bleibt in der Mitte.
	szene = _boss_kampf(gs, &"koenig")
	await _bilder(8)
	fehler = _platz_fehler(szene, 2, 1)
	_check(fehler.is_empty(), "König in der Mitte, Diener links und rechts, gut halb so hoch %s" % [fehler])
	var kampf: Battle = szene.battle
	reihe = _von_links(szene)
	var neu: Combatant = kampf.regel._diener_bauen(kampf.enemies[0].level, kampf.rng)
	_check(kampf.regel_gegner_dazu(neu), "ein Diener kommt dazu")
	await _bilder(6)
	fehler = _platz_fehler(szene, 2, 2)
	_check(fehler.is_empty() and _von_links(szene) == reihe + ([neu] as Array[Combatant]),
		"er steht rechts außen, die anderen bleiben stehen %s" % [fehler])
	kampf.regel_gegner_weg(reihe[1])
	await _bilder(6)
	fehler = _platz_fehler(szene, 1, 2)
	_check(fehler.is_empty(), "einer links geht: der König bleibt in der Mitte %s" % [fehler])
	# Ändert sich die Reihe, während die Kamera bebt, gilt danach dasselbe Maß.
	var buehne = szene._buehne
	var vorher: float = buehne._eintraege[neu]["gefolge"]
	var gemessen: Array[float] = []
	var hoehen: Array[float] = []
	for i in 6:
		buehne.stoss(2.2)
		await _bilder(1)
		buehne._eng_abdruck = []
		await _bilder(1)
		gemessen.append(buehne._eintraege[neu]["gefolge"])
		var sicht: Vector2 = buehne._sicht(buehne._eintraege[kampf.enemies[0]], true)
		hoehen.append(sicht.y - sicht.x)
	_check(gemessen.all(func(g: float) -> bool: return absf(g - vorher) < 0.01) and hoehen.max() - hoehen.min() < 12.0,
		"Kamerabeben verfälscht weder die Größe der Diener noch die des Königs (%.0f–%.0f px)" % [hoehen.min(), hoehen.max()])
	szene.queue_free()
	await _bilder(2)

	# Kokons schlüpfen: Die Begleiter verteilen sich, die Weberin bleibt in der
	# Mitte (volle Besetzung: _test_weberin_voll).
	szene = _boss_kampf(gs, &"weberin")
	await _bilder(8)
	kampf = szene.battle
	fehler = _platz_fehler(szene, 0, 0)
	_check(fehler.is_empty(), "Weberin allein in der Mitte %s" % [fehler])
	var weberin: Variant = kampf.regel
	var je_gelege: int = weberin.KOKONS_JE_GELEGE
	kampf.round_number = weberin.ERSTES_GELEGE
	_check(weberin._legen() and kampf.enemies.size() == 1 + je_gelege, "ein Gelege: %d Kokons" % je_gelege)
	await _bilder(6)
	# Der zweite Kokon einer Seite steht außen, dort streckt ihn der Blickwinkel.
	var aussen := Vector3(0.2, 0.55, 0.66)
	fehler = _platz_fehler(szene, ceili(je_gelege / 2.0), floori(je_gelege / 2.0), aussen)
	_check(fehler.is_empty(), "%d Kokons: abwechselnd links und rechts %s" % [je_gelege, fehler])
	weberin._schluepfen(kampf.enemies[1])
	await _bilder(6)
	fehler = _platz_fehler(szene, ceili(je_gelege / 2.0), floori(je_gelege / 2.0), aussen)
	_check(fehler.is_empty() and _von_links(szene)[0] == kampf.enemies[-1], "der Schlüpfling steht links außen %s" % [fehler])
	szene.queue_free()
	await _bilder(2)

	# Gewöhnliche Bosse: Reihenfolge und Reihe wie immer.
	szene = _grosser_kampf(gs, &"", [&"", &"", &""])
	await _bilder(8)
	var felder: Array = szene._enemy_row.get_children()
	_check(_von_links(szene) == szene.battle.enemies and szene._enemy_row.custom_minimum_size == Vector2.ZERO
		and felder.all(func(f: Node) -> bool: return not f.has_meta(&"seite")), "gewöhnlicher Boss: Reihe unverändert")
	szene.queue_free()
	await _bilder(2)


## Verstöße in einer Gegnerreihe, `reihe` von links nach rechts (Kämpfer beim
## Host, Netz-ID beim Gast): jede Tafel samt Schadensvorschau im Bild, keine auf
## ihrem Nachbarn, auf einer Heldenkarte, ihren Kugeln oder unter dem
## Befehlsfenster, jeder Regeltext ungekürzt, jede Figur ganz im Bild und
## höchstens geringfügig vor ihrem Nachbarn, der Boss die größte.
func _reihe_fehler(ansicht: Node, reihe: Array) -> Array[String]:
	var fehler: Array[String] = []
	var bild := root.get_visible_rect().grow(1.0)
	var unten: Array[Rect2] = [(ansicht._action_box.get_meta(&"fenster") as Control).get_global_rect()]
	for schluessel in ansicht._panels:
		if not schluessel in reihe:
			unten.append((ansicht._panels[schluessel]["root"] as Control).get_global_rect())
			unten.append((ansicht._panels[schluessel]["hp"] as Control).get_global_rect())
			unten.append((ansicht._panels[schluessel]["mp"] as Control).get_global_rect())
	var toleranz := 0.06 if bool(ansicht._buehne.reihe_messung()["eng"]) else float(ansicht._buehne.UEBERLAPP_TOLERANZ)
	var vorher := Rect2()
	var figur_vorher := Rect2()
	var boss_figur := Rect2()
	for k: Variant in reihe:
		var umriss: Rect2 = ansicht._buehne.bild_umriss(k)
		if (ansicht._panels[k]["schild"]["stand"] as Control).visible:
			boss_figur = umriss
	for i in reihe.size():
		var schild: Dictionary = ansicht._panels[reihe[i]]["schild"]
		var r := (schild["root"] as Control).get_global_rect()
		if not bild.encloses(r):
			fehler.append("Tafel %d ragt hinaus %s" % [i + 1, r])
		if i > 0 and r.position.x < vorher.end.x:
			fehler.append("Tafel %d liegt %.0f px auf der vorigen" % [i + 1, vorher.end.x - r.position.x])
		if unten.any(func(u: Rect2) -> bool: return u.intersects(r)):
			fehler.append("Tafel %d liegt auf Karten oder Befehlen %s" % [i + 1, r])
		var vorschau: Label = ansicht._panels[reihe[i]]["preview"]
		var v := vorschau.get_global_rect()
		if not vorschau.text.is_empty() and (not bild.encloses(v) or unten.any(func(u: Rect2) -> bool: return u.intersects(v))):
			fehler.append("Vorschau %d verdeckt oder außerhalb %s" % [i + 1, v])
		if (schild["regel"] as Label).is_visible_in_tree() and not _zu_breit(schild["regel"]).is_empty():
			fehler.append(_zu_breit(schild["regel"]))
		var figur: Rect2 = ansicht._buehne.bild_umriss(reihe[i])
		if not bild.encloses(figur):
			fehler.append("Figur %d ragt hinaus %s" % [i + 1, figur])
		var ueber := (figur_vorher.end.x - figur.position.x) / minf(figur.size.x, figur_vorher.size.x) if i > 0 else 0.0
		if ueber > toleranz:
			fehler.append("Figur %d verdeckt %.0f %% der vorigen" % [i + 1, ueber * 100.0])
		# Wie im Layout-Selbsttest: in Höhe und Fläche die größte Figur.
		if figur != boss_figur and (boss_figur.size.y <= figur.size.y * 1.08 or boss_figur.get_area() <= figur.get_area() * 1.15):
			fehler.append("Figur %d (%s) neben dem Boss (%s) zu groß" % [i + 1, figur.size.round(), boss_figur.size.round()])
		vorher = r
		figur_vorher = figur
	return fehler


## Die Weberin mit einem geschlüpften und einem neuen Gelege (7 Gegner) und mit
## der vollen Bühne (BOSS_RUF_MAX_GEGNER: aus dem zweiten Gelege ist ein vierter
## Schlüpfling dazugekommen, dann folgt das dritte).
func _test_weberin_voll(gs: Node) -> void:
	print("Kampfszene: Weberin mit Schlüpflingen und Kokons:")
	for f: Array in [FENSTER[0], FENSTER[1], FENSTER[4]]:
		await _weberin_lage(gs, f, 7)
	for f: Array in FENSTER:
		await _weberin_lage(gs, f, EnemyFactory.BOSS_RUF_MAX_GEGNER)
	_fenster(FENSTER[0][1])
	gs.pending_battle = {}
	await _bilder(2)


## Kampf gegen die Weberin mit so vielen Gegnern im Fenster f, zur Ruhe gekommen.
func _weberin_aufbauen(gs: Node, f: Array, anzahl: int) -> Node:
	_fenster(f[1], f[2])
	var szene := _boss_kampf(gs, &"weberin")
	await _bilder(4)
	var kampf: Battle = szene.battle
	var regel: Variant = kampf.regel
	var je: int = regel.KOKONS_JE_GELEGE
	kampf.round_number = regel.ERSTES_GELEGE
	regel._legen()
	await _bilder(3)
	for kokon in kampf.enemies.slice(1):
		regel._schluepfen(kokon)
		await _bilder(2)
	while kampf.enemies.size() + je < anzahl:
		# Ein weiteres Gelege, aus dem nur einer schlüpft.
		kampf.round_number += regel.GELEGE_ABSTAND
		regel._legen()
		await _bilder(2)
		var gelege := kampf.enemies.slice(-je)
		regel._schluepfen(gelege[0])
		for i in range(1, je):
			gelege[i].hp = 0
		regel.rundenbeginn()  # räumt die zerstörten ab
		await _bilder(2)
	kampf.round_number += regel.GELEGE_ABSTAND
	regel._legen()
	szene._refresh_all()
	await create_timer(2.0).timeout  # Auftritt und Breiten kommen zur Ruhe
	return szene


## Alles frei und im Bild, sie in der Mitte, jeder Gegner mit den Tasten
## wählbar, auch mit langer Schadensvorschau. Beim Gast ebenso.
func _weberin_lage(gs: Node, f: Array, anzahl: int) -> void:
	var szene: Node = await _weberin_aufbauen(gs, f, anzahl)
	var kampf: Battle = szene.battle
	var je: int = (kampf.regel as Variant).KOKONS_JE_GELEGE
	var name := "%s, %d Gegner" % [f[0], anzahl]
	var reihe := _von_links(szene)
	var links := reihe.find(kampf.enemies[0])
	var rechts := reihe.size() - 1 - links
	_check(reihe.size() == anzahl and reihe.filter(func(c: Combatant) -> bool: return c.boss_figur == &"kokon").size() == je
		and absi(links - rechts) <= 1, "%s: %d Kokons, %d Begleiter links, %d rechts" % [name, je, links, rechts])
	# Ganz außen streckt der Blickwinkel einen Kokon in die Breite (0,64), und im
	# 4:3-Fenster wächst die Weberin mit der Bildhöhe, er nicht (0,17 so hoch).
	var fehler := _platz_fehler(szene, links, rechts, Vector3(0.16, 0.55, 0.66)) + _reihe_fehler(szene, reihe)
	_check(fehler.is_empty(), "%s: Weberin in der Mitte, Tafeln und Figuren frei %s" % [name, fehler])
	# Zielwahl mit einem Skill, der viel zu sagen hat.
	var held: Combatant = szene._active
	held.peak_level = 20
	held.innate_spell_damage = 90000
	held.skills = [_test_skill("Testfeuer", [&"src_spell", &"elem_fire"])]
	szene._begin_target_selection(held.skills[0])
	await create_timer(1.0).timeout  # die Breiten gleiten (KampfBuehne3D.GLEIT_ZEIT)
	fehler = _reihe_fehler(szene, reihe)
	var folge: Array = []
	var knopf := root.gui_get_focus_owner()
	for i in reihe.size():
		folge.append(szene._enemy_buttons.find_key(knopf))
		if knopf != null:
			knopf = knopf.find_valid_focus_neighbor(SIDE_RIGHT)
	_check(folge == reihe and fehler.is_empty(), "%s: jeder Gegner mit „rechts“ erreichbar, Vorschau „%s“ passt %s" % [
		name, (szene._panels[reihe[0]]["preview"] as Label).text, fehler])

	var gast = await _gast_dazu(szene)
	await create_timer(2.0).timeout
	var ids := reihe.map(func(c: Combatant) -> int: return int(szene._net_ids[c]))
	fehler = _reihe_fehler(gast, ids)
	var mitte := (gast._panels[ids[links]]["root"] as Control).get_global_rect().get_center().x
	if absf(mitte - root.get_visible_rect().get_center().x) > 2.0:
		fehler.append("Boss-Feld bei %.0f px" % mitte)
	_check(gast._ziel_reihenfolge("e") == ids and fehler.is_empty(),
		"%s, Gast: dieselbe Reihe, Weberin in der Mitte %s" % [name, fehler])
	gast._show_enemy_targets({"kind": "skill", "skill": 0})
	gast._on_net_message(0, "vorschau", JSON.parse_string(JSON.stringify(szene._vorschau_paket(held, 0))))
	await create_timer(1.0).timeout
	fehler = _reihe_fehler(gast, ids)
	var fenster := (gast._action_box.get_meta(&"fenster") as Control).get_global_rect().grow(1.0)
	var texte: Array = []
	knopf = root.gui_get_focus_owner()
	for i in reihe.size():
		if not knopf is Button or not fenster.encloses(knopf.get_global_rect()):
			fehler.append("Ziel %d nicht im Befehlsfenster" % (i + 1))
			break
		texte.append((knopf as Button).text.get_slice(" (", 0))
		knopf = knopf.find_valid_focus_neighbor(SIDE_BOTTOM)
		if knopf != null:
			knopf.grab_focus()
			await _bilder(2)
	_check(texte == reihe.map(func(c: Combatant) -> String: return c.display_name) and fehler.is_empty(),
		"%s, Gast: jeder Gegner mit „unten“ erreichbar, Vorschau passt %s" % [name, fehler])
	gast.queue_free()
	szene.queue_free()
	await _bilder(2)


## Bosse mit eigener Standfestigkeit: Beschriftung ungekürzt, Kästchen als
## einzelne Felder zu erkennen, die Leiste in ihrem Schild; Host und Gast.
func _test_stand_leiste(gs: Node) -> void:
	print("Kampfszene: Standfestigkeits-Leiste langer Leisten:")
	for f: Array in FENSTER:
		_fenster(f[1], f[2])
		var fehler: Array[String] = []
		var gesehen: Array[String] = []
		for id in GrosseBosse.REIHE:
			var szene := _boss_kampf(gs, id)
			await _bilder(3)
			var boss: Combatant = szene.battle.enemies[0]
			if boss.stand_max == Battle.STAND_PUNKTE:
				szene.queue_free()
				await _bilder(2)
				continue
			var gast = await _gast_dazu(szene)
			for sprache in ["de", "en"]:
				Loc.set_language(sprache)
				szene._refresh_all()
				gast._apply_state(_paket(szene))
				await _bilder(3)
				for schild: Dictionary in [szene._panels[boss]["schild"], gast._panels[int(szene._net_ids[boss])]["schild"]]:
					var leiste := schild["stand"] as Control
					var feld := (leiste.size.x + 2.0) / boss.stand_max - 2.0
					var soll := Loc.pick("Standfestigkeit %d/%d", "Poise %d/%d") % [boss.stand_max, boss.stand_max]
					if _leiste(schild) != soll or not _zu_breit(leiste.get_child(0)).is_empty() or feld < 4.0 \
							or not (schild["root"] as Control).get_global_rect().encloses(leiste.get_global_rect()):
						fehler.append("%s %s: „%s“, %.1f px je Kästchen" % [id, sprache, _leiste(schild), feld])
					elif sprache == "de":
						gesehen.append("%d Kästchen zu %.1f px" % [boss.stand_max, feld])
			Loc.set_language("de")
			gast.queue_free()
			szene.queue_free()
			await _bilder(2)
		_check(fehler.is_empty() and not gesehen.is_empty(), "%s: %s %s" % [f[0], gesehen, fehler])
	_fenster(FENSTER[0][1])
	gs.pending_battle = {}
	await _bilder(2)


## Große Bosse und ihre Begleiter bei allen Fenstergrößen: Die Gestalt füllt
## den Platz zwischen Meldungsfenster und Schild und ragt in keines hinein,
## gemessen an ihren Eckpunkten. Im 4:3-Bild ist mehr Platz, als sie braucht.
func _test_boss_im_bild(gs: Node) -> void:
	print("Kampfszene: große Bosse bei allen Fenstergrößen:")
	for f: Array in FENSTER:
		_fenster(f[1], f[2])
		var bild := root.get_visible_rect().size
		var fehler: Array[String] = []
		var werte: Array[String] = []
		for id: StringName in GrosseBosse.REIHE:
			var szene := _boss_kampf(gs, id)
			await _bilder(8)
			var decke: float = (szene._buehne.deckel as Control).get_global_rect().end.y
			var boss_r := Rect2()
			for c: Combatant in szene.battle.enemies:
				if not c.boss_figur in BossBau.ARTEN:
					continue
				var r: Rect2 = _ruhe_lage(szene._buehne, c, FigurenBau.fuer_kaempfer(c))["r"]
				var schild: float = (szene._panels[c]["schild"]["root"] as Control).get_global_rect().position.y
				var masse := "%s %.0f × %.0f px, %.0f unter dem Fenster, %.0f über dem Schild" % [c.display_name,
					r.size.x, r.size.y, r.position.y - decke, schild - r.end.y]
				if r.position.x < 0.0 or r.end.x > bild.x or r.position.y < decke or r.end.y > schild + 1.0:
					fehler.append("ragt hinaus: " + masse)
				if BossBau.GEFOLGE.has(c.boss_figur):
					if r.size.y > boss_r.size.y * 0.55 or r.size.y < boss_r.size.y * 0.2:
						fehler.append("%s neben %.0f px" % [masse, boss_r.size.y])
				else:
					boss_r = r
					werte.append(masse)
					if bild.y < 900.0 and r.position.y > decke + 20.0 and r.end.y < schild - 20.0:
						fehler.append("zu klein: " + masse)
			szene.queue_free()
			await _bilder(2)
		_check(fehler.is_empty(), "%s (Bild %.0f × %.0f): alle zehn im Bild, Begleiter höchstens gut halb so hoch %s" % [
			f[0], bild.x, bild.y, fehler])
		print("      " + "\n      ".join(werte))
	_fenster(FENSTER[0][1])


## Die Startmeldung der Regel eines großen Bosses folgt auf seinen Auftritt.
func _test_boss_meldungen(gs: Node) -> void:
	var szene := _boss_kampf(gs, &"ahnin")
	await _bilder(3)
	var zeilen: PackedStringArray = (szene._log_label as RichTextLabel).get_parsed_text().split("\n", false)
	_check(zeilen.size() >= 2 and zeilen[0] == load("res://scripts/ui/kampf_ui.gd").auftritt_meldung(
		[szene.battle.enemies[0].display_name]), "Log: erst der Auftritt, dann die Meldung der Regel %s" % [zeilen])
	szene.queue_free()
	await _bilder(2)


## Alles, was der Host über seinen Kampf schickt, als Paket nach JSON und zurück.
func _paket(szene: Node) -> Dictionary:
	var einheiten: Array = []
	for c in szene.battle.players:
		einheiten.append(szene._unit_data(c, "p"))
	for c in szene.battle.enemies:
		einheiten.append(szene._unit_data(c, "e"))
	var folge: Array = szene.zugfolge().map(func(c: Combatant) -> int: return int(szene._net_ids[c]))
	return JSON.parse_string(JSON.stringify({"round": 1, "units": einheiten, "order": folge, "active": -1,
		"bilanz": szene._bilanz()}))


## Gast-Ansicht zu diesem Kampf.
func _gast_dazu(szene: Node) -> Node:
	var gast = load("res://scenes/battle/coop_battle_scene.tscn").instantiate()
	root.add_child(gast)
	await _bilder(3)
	gast._my_name = szene.battle.players[0].display_name
	gast._apply_state(_paket(szene))
	return gast


func _zugfelder(szene: Node) -> Array:
	return szene._turn_bar.get_children().filter(func(k: Node) -> bool:
		return k is PanelContainer and not k.is_queued_for_deletion())


## Der zweite Zug des Glockenwächters steht in der Leiste, auch bei voller
## Besetzung und großer Oberfläche im Bild (Host und Gast).
func _test_zweiter_zug(gs: Node) -> void:
	print("Kampfszene: zweiter Zug eines großen Bosses in der Zugleiste:")
	for f: Array in [FENSTER[0], FENSTER[6]]:
		_fenster(f[1], f[2])
		var szene := _boss_kampf(gs, &"glocke")
		await _bilder(4)
		var kampf: Battle = szene.battle
		var boss := kampf.enemies[0]
		while kampf.enemies.size() < EnemyFactory.BOSS_RUF_MAX_GEGNER:
			if not kampf.regel_gegner_dazu(EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 5, kampf.rng)):
				break
		var alle := kampf.players.size() + kampf.enemies.size()
		_check(szene.zugfolge().size() == alle and szene.zugfolge().count(boss) == 1,
			"%s: vor dem vierten Schlag ein Zug je Kämpfer (%d)" % [f[0], alle])
		kampf.regel._schlaege = kampf.regel.SCHLAEGE_MAX
		szene._refresh_all()
		var gast = await _gast_dazu(szene)
		await _bilder(4)
		var folge: Array[Combatant] = szene.zugfolge()
		_check(folge.size() == alle + 1 and folge.count(boss) == 2 and folge[-1] == boss,
			"Befehlsphase: sein zweiter Zug steht am Ende (%d Züge)" % folge.size())
		for wer: Array in [["Host", szene], ["Gast", gast]]:
			var leiste: Control = wer[1]._turn_bar
			_check(_zugfelder(wer[1]).size() == alle + 1 and root.get_visible_rect().encloses(leiste.get_global_rect()),
				"%s: %d Felder, die Leiste liegt im Bild (%.0f von %.0f px)" % [wer[0], _zugfelder(wer[1]).size(),
				leiste.size.x, root.get_visible_rect().size.x])
		# Rundenphase: Der Erste handelt, alle anderen und der zweite Zug folgen.
		kampf._queue.assign(folge.slice(1))
		szene._active = folge[0]
		szene._resolving = true
		_check(szene.zugfolge() == folge, "Rundenphase: auch dort nicht abgeschnitten")
		szene._resolving = false
		gast.queue_free()
		szene.queue_free()
		await _bilder(2)
	_fenster(FENSTER[0][1])


## Wartet, bis die Figur eines Gefallenen verschwunden ist (höchstens 3 s).
func _bis_verschwunden(buehne: Variant, schluessel: Variant) -> bool:
	var start := Time.get_ticks_msec()
	while (buehne._eintraege[schluessel]["fig"] as Node3D).visible and Time.get_ticks_msec() - start < 3000:
		await process_frame
	return not (buehne._eintraege[schluessel]["fig"] as Node3D).visible


## Steht ein Gefallener wieder auf, erscheint der Effekt dazu an seinem Platz,
## obwohl seine Figur noch unsichtbar ist. Gefallene bekommen weiter keine.
func _test_effekt_beim_aufstehen(gs: Node) -> void:
	print("Kampfszene: Effekt beim Aufstehen (Zwilling, Arm):")
	# Ohne Kamerabeben: Der Auftritt des Bosses schüttelt sie zufällig und nach
	# Uhrzeit, das verschöbe die gemessenen Orte (nicht gespeichert).
	var einstellungen: Node = root.get_node(^"Settings")
	var wackeln: bool = einstellungen.bildschirm_wackeln
	einstellungen.bildschirm_wackeln = false
	for fall: Array in [[&"zwillinge", 1], [&"torwaechter", 1]]:
		var szene := _boss_kampf(gs, fall[0])
		await _bilder(8)
		var wer: Combatant = szene.battle.enemies[fall[1]]
		var gast = await _gast_dazu(szene)
		await _bilder(8)
		var id := int(szene._net_ids[wer])
		wer.hp = 0
		gast._apply_state(_paket(szene))
		var weg: bool = await _bis_verschwunden(szene._buehne, wer) and await _bis_verschwunden(gast._buehne, id)
		gast._effekte([{"art": "treffer", "von": -1, "an": id}])
		_check(weg and szene._ort_fuer(wer) == null and gast._ort_fuer(id) == null,
			"%s gefallen: kein Ort für Effekte (Host und Gast)" % wer.display_name)
		wer.hp = 10
		var ort: Variant = szene._ort_fuer(wer)
		# Beim Gast kommt der Effekt vor dem neuen Stand.
		gast._effekte([{"art": "beschwoerung", "von": -1, "an": id}])
		var ort_gast: Variant = gast._ort_fuer(id)
		await _bilder(8)
		var steht: Vector3 = szene._buehne.figur_mitte(wer)
		var steht_gast: Vector3 = gast._buehne.figur_mitte(id)
		_check(ort != null and (ort["welt"] as Vector3).distance_to(steht) < 0.1,
			"%s steht auf: Effekt an seiner Körpermitte %s, dort steht er dann %s" % [wer.display_name, ort, steht])
		_check(ort_gast != null and (ort_gast["welt"] as Vector3).distance_to(steht_gast) < 0.1,
			"beim Gast ebenso, noch vor dem neuen Stand %s, dann %s" % [ort_gast, steht_gast])
		gast.queue_free()
		szene.queue_free()
		await _bilder(2)
	einstellungen.bildschirm_wackeln = wackeln


## Gegnerfiguren stehen beim Gast so groß wie beim Host: gewöhnliche Bosse mit
## großer Figur und ein großer Boss. Befehle und Karten bleiben im Bild, auch
## bei 130 % Oberfläche.
func _test_gast_figuren(gs: Node) -> void:
	print("Co-op-Kampfansicht: Gegnerfiguren so groß wie beim Host:")
	var netz: Node = root.get_node(^"Net")
	var name_vorher: String = netz._my_hero_name
	for f: Array in FENSTER:
		_fenster(f[1], f[2])
		for art: StringName in [&"schleimgott", &"kristallkoenigin", &"glocke"]:
			var szene: Node
			if art == &"glocke":
				szene = _boss_kampf(gs, art)
			else:
				szene = _gewoehnlicher_boss(gs, art)
			await _bilder(4)
			netz._my_hero_name = szene.battle.players[0].display_name
			var gast = await _gast_dazu(szene)
			gast._show_command_menu()
			await _bilder(6)
			var boss: Combatant = szene.battle.enemies[0]
			var id := int(szene._net_ids[boss])
			var host_px: float = (szene._buehne._eintraege[boss]["ph"] as Control).size.y
			var gast_px: float = (gast._buehne._eintraege[id]["ph"] as Control).size.y
			var bild := root.get_visible_rect()
			var unten := 0.0
			for teil: Control in [gast._action_box.get_meta(&"fenster"), gast._party_row]:
				unten = maxf(unten, teil.get_global_rect().end.y)
			var host_unten := 0.0
			for teil: Control in [szene._action_box.get_meta(&"fenster"), szene._party_row]:
				host_unten = maxf(host_unten, teil.get_global_rect().end.y)
			var tafel: Dictionary = gast._panels[id]
			_check(absf(host_px - gast_px) <= (2.0 if art == &"glocke" or f[2] > 1.0 else 0.0) and maxf(unten, host_unten) <= bild.end.y
				and (tafel["schild"]["werte"] as Control).visible == bool(tafel["mit_werten"])
				and String((tafel["root"] as Control).tooltip_text).contains(szene.abwehr_werte(boss)["ruestung"]),
				"%s, %s: Figurplatz Host %.0f, Gast %.0f px; Unterkante Host %.0f, Gast %.0f von %.0f; Wertzeile %s" % [
				f[0], boss.display_name, host_px, gast_px, host_unten, unten, bild.end.y,
				"im Schild" if tafel["mit_werten"] else "im Tooltip"])
			gast.queue_free()
			szene.queue_free()
			await _bilder(2)
	netz._my_hero_name = name_vorher
	_fenster(FENSTER[0][1])


func _gewoehnlicher_boss(gs: Node, art: StringName) -> Node:
	gs.first_time("kampf")
	gs.party = TestContent.make_party()
	gs.current_run = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var boss := EnemyFactory.build(EnemyLibrary.get_archetype(art), 5, rng)
	boss.is_boss = true
	gs.pending_battle = {"enemy_id": -1, "is_boss": false, "enemies": [boss] as Array[Combatant]}
	var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
	root.add_child(szene)
	return szene


## Der Auftritt beim Gast hält nur dessen eigenes Menü zurück.
func _test_gast_auftritt(gs: Node) -> void:
	print("Co-op-Kampfansicht: Auftritt des großen Bosses und Befehlsmenü:")
	var netz: Node = root.get_node(^"Net")
	var party: Array[Combatant] = TestContent.make_party()
	gs.party = party
	var name_vorher: String = netz._my_hero_name
	netz._my_hero_name = party[0].display_name
	var blende: Node = root.get_node(^"Blende")
	var sofort_vorher: bool = blende.sofort
	blende.sofort = false
	var szene = load("res://scenes/battle/coop_battle_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	szene._my_name = party[0].display_name
	szene._apply_state({"round": 1, "units": [
		{"id": 0, "side": "p", "name": party[0].display_name, "hp": 50, "maxhp": 50, "mp": 9, "maxmp": 9, "alive": true},
		{"id": 1, "side": "e", "name": "Boss", "hp": 40, "maxhp": 40, "alive": true, "boss": true, "arch": "wolf",
			"gboss": "glocke", "bfig": "glocke"}]})
	await _bilder(2)
	var angriff := Loc.pick("Angriff", "Attack")
	szene._show_command_menu()  # der Host fragt schon
	await _bilder(1)
	_check(szene._auftritt_laeuft and not _knopf_texte(szene).has(angriff), "das Menü wartet auf den Auftritt")
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(not szene._auftritt_laeuft and _knopf_texte(szene).has(angriff), "Abbrechen beendet ihn, das Menü öffnet")
	szene.queue_free()
	await _bilder(2)
	# Wählt der Host für den Gast, beginnt die Runde unter dem Banner: Es geht, das Menü bleibt zu.
	szene = load("res://scenes/battle/coop_battle_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	szene._my_name = party[0].display_name
	var boss := {"id": 1, "side": "e", "name": "Boss", "hp": 40, "maxhp": 40, "alive": true, "boss": true, "arch": "wolf",
		"gboss": "glocke", "bfig": "glocke"}
	szene._apply_state({"round": 1, "units": [boss], "order": [1], "active": -1})
	await _bilder(2)
	szene._show_command_menu()
	_check(szene._auftritt_laeuft and szene._menue_wartet, "das Banner steht, der Host fragt")
	szene._apply_state({"round": 1, "units": [boss], "order": [1], "active": 1})
	await _bilder(2)
	_check(not szene._auftritt_laeuft and not _knopf_texte(szene).has(angriff), "die Runde läuft: Banner weg, kein Menü")
	szene.queue_free()
	await _bilder(2)
	blende.sofort = sofort_vorher
	netz._my_hero_name = name_vorher


## Zeilen des ersten Siegs im Ergebnisfenster (Host und Gast).
func _test_erstsieg_zeilen(gs: Node) -> void:
	print("Ergebnisfenster: erster Sieg über einen großen Boss:")
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	var erstsieg := {"id": &"glocke", "gold": 16501, "rune": &"rune_legendaer"}
	var zeilen: Array = kampf_ui.erstsieg_zeilen(erstsieg)
	var texte: Array = zeilen.map(func(z: Array) -> String: return (z[0] as Label).text)
	_check(texte == gs.erstsieg_texte(erstsieg) and texte.size() == 4, "Texte wie vereinbart (%s)" % [texte])
	_check(zeilen.map(func(z: Array) -> StringName: return z[1]) == [&"", &"gold", &"", &""]
		and zeilen.map(func(z: Array) -> StringName: return z[2]) == [&"", &"", &"rune_legendaer", &""],
		"Gold- und Runen-Symbol an ihren Zeilen")
	for z: Array in zeilen:
		(z[0] as Label).free()
	_check(kampf_ui.erstsieg_zeilen({}).is_empty(), "ohne ersten Sieg keine Zeile")


## Blitzsieg im Sieg-Fenster: nach Runde 1 eine Zeile mit dem Gold-Bonus, der im
## Gold-Betrag steckt und dem Konto gutgeschrieben ist; ab Runde 3 keine Zeile.
func _test_blitzsieg_fenster(gs: Node) -> void:
	print("Kampfszene: Blitzsieg im Ergebnisfenster:")
	for runde in [1, 3]:
		var party: Array[Combatant] = TestContent.make_party()
		var rng := RandomNumberGenerator.new()
		rng.seed = 29
		gs.party = party
		gs.start_run()
		gs.current_run["card"] = TestContent.karte(29, 5)
		var gegner: Array[Combatant] = [EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 5, rng)]
		gs.pending_battle = {"enemy_id": 3, "is_boss": false, "enemies": gegner, "ueberraschung": 0}
		var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
		root.add_child(szene)
		await _bilder(8)
		var battle: Battle = szene.battle
		party[0].stat_points = 3
		battle.round_number = runde
		for f in battle.enemies:
			f.hp = 0
		battle.is_over = true
		var gold_vorher: int = gs.gold
		var level_vorher := {}
		for held in party:
			held.xp = 0
			level_vorher[held] = held.level
		battle.battle_ended.emit(true)
		var gewonnen: int = gs.gold - gold_vorher
		var texte: Array[String] = []
		for kind in szene.get_children():
			if kind is CenterContainer:
				for label in kind.find_children("*", "Label", true, false):
					texte.append((label as Label).text)
		if party.all(func(held: Combatant) -> bool: return held.level == int(level_vorher[held])):
			_check(texte.has("Unverteilte Statuspunkte: %s 3 (im Inventar verteilen, Taste I)" % party[0].display_name),
				"ohne Aufstieg nennt das Fenster offene Statuspunkte mit Taste")
		var zeilen := texte.filter(func(t: String) -> bool:
			return t.begins_with(Loc.pick("Blitzsieg", "Swift victory")))
		if runde == 1:
			var bonus := roundi((gewonnen / (1.0 + Battle.BLITZSIEG_GOLD)) * Battle.BLITZSIEG_GOLD)
			_check(zeilen.size() == 1 and ("+%d Gold" % gewonnen) in texte and gewonnen > 0
				and String(zeilen[0]).ends_with("(+%d)" % bonus),
				"Runde 1: %d Gold, Zeile %s" % [gewonnen, zeilen])
		else:
			_check(zeilen.is_empty() and ("+%d Gold" % gewonnen) in texte,
				"Runde %d: keine Blitzsieg-Zeile (%s)" % [runde, zeilen])
		szene.queue_free()
		gs.pending_battle = {}
		gs.clear_run()
		await _bilder(2)


## Serie im Sieg-Fenster: Bonus auf die XP und eine Zeile auf der Beute-Seite;
## ohne Serie nichts davon. Der Bosssieg auf einer Haupt-Ebene öffnet den
## nächsten Einstieg und merkt, ob er für Serie und Echo zählt (gegen eine
## überlegene Party nicht).
func _test_sieg_mit_serie(gs: Node) -> void:
	print("Kampfszene: Bosssieg mit und ohne Serie:")
	var tiefste_vorher: int = gs.tiefste_ebene
	var echo_vorher: Dictionary = gs.echo.duplicate()
	const EBENE := 8  # Ebene 9: Boss-Ebene, dritter Boss
	for fall in [[0, false], [2, false], [2, true]]:
		var serie: int = fall[0]
		var ueberlegen: bool = fall[1]
		var wer := "Serie %d%s" % [serie, ", überlegene Party" if ueberlegen else ""]
		var party: Array[Combatant] = TestContent.make_party()
		var rng := RandomNumberGenerator.new()
		rng.seed = 23
		gs.party = party
		var stufe := HauptDungeon.stufe(EBENE)
		if ueberlegen:
			while party[0].level < stufe + DungeonGenerator.UEBERLEGEN_AB:
				party[0].gain_xp(party[0].xp_to_next())
		gs.echo.clear()
		gs.tiefste_ebene = EBENE - 2
		gs.start_run(EBENE - 2)
		gs.ebene_wechseln(EBENE)
		gs.current_run["serie"] = serie
		var karte: DungeonCard = gs.current_run["card"]
		var bosse_vorher: int = gs.chronik_wert("bosse")
		var boss := EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), stufe, rng)
		boss.is_boss = true
		var gegner: Array[Combatant] = [boss]
		gs.pending_battle = {"enemy_id": -1, "is_boss": true, "enemies": gegner, "ueberraschung": 0}
		var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
		root.add_child(szene)
		await _bilder(8)
		var battle: Battle = szene.battle
		var faktor := DungeonGenerator.serien_faktor(serie)
		var xp_erwartet := 0
		for teil in LootGenerator.xp_fuer_helden(gegner, true, karte.card_affix_ids, party, faktor).values():
			xp_erwartet += int(teil)
		var xp_ohne := 0
		for teil in LootGenerator.xp_fuer_helden(gegner, true, karte.card_affix_ids, party).values():
			xp_ohne += int(teil)
		for f in battle.enemies:
			f.hp = 0
		battle.is_over = true
		battle.battle_ended.emit(true)
		var fenster: CenterContainer = null
		for kind in szene.get_children():
			if kind is CenterContainer:
				fenster = kind
		var texte: Array[String] = []
		var knoepfe: Array[String] = []
		if fenster != null:
			for label in fenster.find_children("*", "Label", true, false):
				texte.append((label as Label).text)
			for knopf in fenster.find_children("*", "Button", true, false):
				knoepfe.append((knopf as Button).text)
		var bilanz_xp := int(gs.current_run["bilanz"]["xp"])
		_check(bilanz_xp == xp_erwartet and (serie == 0 or xp_erwartet > xp_ohne),
			"%s: verteilte XP %d (ohne Serie %d)" % [wer, bilanz_xp, xp_ohne])
		_check(gs.current_run.get("boss_defeated") == true and gs.current_run.get("boss_zaehlt") == (not ueberlegen),
			"%s: der Bosssieg merkt, ob er für die Serie zählt" % wer)
		_check(gs.tiefste_ebene == EBENE + 1 and gs.current_run.get("neuer_rekord") == true
			and gs.chronik_wert("bosse") == bosse_vorher + 1,
			"%s: der nächste Einstieg ist sofort offen (Ebene %d), Boss in der Chronik" % [wer, gs.tiefste_ebene + 1])
		_check(gs.echo_siege(3) == (0 if ueberlegen else 1), "%s: Echo %d" % [wer, gs.echo_siege(3)])
		if serie == 0:
			_check(not "\n".join(texte).contains(Loc.pick("Serie", "Streak")), "ohne Serie: keine Zeile zur Serie im Sieg-Fenster")
		else:
			_check(Loc.pick("Serie 2: +20 % XP und Beute", "Streak 2: +20% XP and loot") in texte,
				"%s: Sieg-Fenster nennt die Serie und ihren Bonus" % wer)
		_check(Loc.pick("Weiter", "Continue") in knoepfe and not "\n".join(texte + knoepfe).contains(Loc.pick("Karte", "map")),
			"%s: „Weiter“ führt zum Rastlager, keine Karte als Belohnung" % wer)
		szene.queue_free()
		gs.pending_battle = {}
		gs.kampf_abschluss = Callable()
		gs.clear_run()
		await _bilder(2)
	gs.tiefste_ebene = tiefste_vorher
	gs.echo.clear()
	gs.echo.merge(echo_vorher)


## Erster Sieg über die Blinde Ahnin: Das seltene Teil mit Wandel-Affix ist der
## erste Fund im Sieg-Fenster, mit Name und Seltenheit, beim Host und beim
## Gast. Jeder bekommt sein eigenes; der Gast sieht das des Hosts nicht.
func _test_ahnin_teil(gs: Node) -> void:
	print("Sieg-Fenster: Teil aus dem ersten Sieg über die Ahnin:")
	const EBENE := 14
	var tiefste_vorher: int = gs.tiefste_ebene
	var grosse_vorher: Dictionary = gs.grosse_bosse.duplicate(true)
	var echo_vorher: Dictionary = gs.echo.duplicate()
	var netz: Node = root.get_node(^"Net")
	var name_vorher: String = netz._my_hero_name
	var autosave_vorher: bool = netz.autosave
	netz.autosave = false
	for als_gast in [false, true]:
		var wer := "Gast" if als_gast else "Einzelspiel"
		gs.grosse_bosse.clear()
		gs.echo.clear()
		gs.boss_wahlen.clear()
		gs.inventory.clear()
		gs.tiefste_ebene = EBENE - 2
		var party: Array[Combatant] = TestContent.make_party()
		gs.party = party
		var fenster: Node = null
		var szene: Node = null
		if als_gast:
			netz._my_hero_name = party[0].display_name
			szene = load("res://scenes/battle/coop_battle_scene.tscn").instantiate()
			root.add_child(szene)
			await _bilder(3)
			var gewinn := {"xp": 10, "gold": 40, "materials": {}, "items": [ItemLibrary.make_item(&"schwert", 7).to_dict()],
				"medaillen": 0, "kampf": true, "boss": true, "portal": false, "deckel": 3, "boss_ebene": EBENE}
			netz._apply_gains(gewinn)
			szene._on_gains(gewinn)  # ohne Verbindung hört die Szene nicht auf Net
			szene._on_battle_ended({"victory": true})
			await _bilder(3)
			fenster = szene._result_overlay
		else:
			gs.start_run(EBENE - 2)
			gs.ebene_wechseln(EBENE)
			var rng := RandomNumberGenerator.new()
			rng.seed = 41
			var boss := EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), HauptDungeon.stufe(EBENE), rng)
			boss.is_boss = true
			gs.pending_battle = {"enemy_id": -1, "is_boss": true, "enemies": [boss] as Array[Combatant], "ueberraschung": 0}
			szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
			root.add_child(szene)
			await _bilder(8)
			boss.hp = 0
			szene.battle.is_over = true
			szene.battle.battle_ended.emit(true)
			fenster = szene.get_children().filter(func(k: Node) -> bool: return k is CenterContainer).back()
		var funde: Array = fenster.find_children("*", "BeuteZeile", true, false) if fenster != null else []
		var mit_wandel := funde.filter(func(z: Node) -> bool:
			return z.gegenstand.affixes.any(func(a: Affix) -> bool: return a.ist_wandel()))
		_check(mit_wandel.size() == 1 and funde[0] == mit_wandel[0], "%s: genau ein Teil mit Wandel, der erste von %d Funden"
			% [wer, funde.size()])
		if mit_wandel.size() == 1:
			var teil: ItemInstance = mit_wandel[0].gegenstand
			var texte := _label_texte(mit_wandel[0])
			var zeile := "%s (%s)" % [teil.get_display_name(), Loc.pick("Selten", "Rare")]
			_check(teil.rarity == Enums.Rarity.RARE and zeile in texte, "%s: „%s“ steht in seiner Zeile %s" % [wer, zeile, texte])
			var eigene: Array = gs.inventory.filter(func(i: ItemInstance) -> bool:
				return i.get_display_name() == teil.get_display_name() and i.rarity == teil.rarity)
			_check(eigene.size() == 1, "%s: es liegt einmal in den Taschen" % wer)
		_check(Loc.pick("Erster Sieg: %s", "First victory: %s") % GrosseBosse.anzeige_name(&"ahnin") in _label_texte(fenster),
			"%s: das Fenster nennt den ersten Sieg" % wer)
		_check(_label_texte(fenster).count(Loc.pick("Essenz: %s", "Essence: %s") % GrosseBosse.anzeige_name(&"ahnin")) == 1
			and gs.essenzen_frei(&"ahnin") == 1, "%s: und seine Boss-Essenz" % wer)
		_check(gs.boss_wahlen.size() == 1 and int(gs.boss_wahlen[0]["ebene"]) == EBENE, "%s: danach liegt die eigene Wahl bereit" % wer)
		gs.boss_wahlen.clear()
		if not als_gast:
			await _test_essenz_zeile(gs, EBENE)
		szene.queue_free()
		gs.pending_battle = {}
		gs.kampf_abschluss = Callable()
		gs.clear_run()
		await _bilder(2)
	netz.autosave = autosave_vorher
	netz._my_hero_name = name_vorher
	gs.inventory.clear()
	gs.tiefste_ebene = tiefste_vorher
	gs.grosse_bosse = grosse_vorher
	gs.echo.clear()
	gs.echo.merge(echo_vorher)


## Weitere Siege über denselben großen Boss: Die Zeile „Essenz“ steht genau dann da,
## wenn der Zählstand eine neue bringt (beim zweiten, dritten und fünften gezählten Sieg);
## eine Wahl gibt es nicht mehr.
func _test_essenz_zeile(gs: Node, ebene: int) -> void:
	var nummer := DungeonGenerator.boss_nummer(ebene)
	for vorher: int in 6:
		var bringt_eine := vorher + 1 in [2, 3, 5]
		gs.echo[nummer] = vorher
		for held: Combatant in gs.party:
			held.level = 1
		gs.current_run["boss_defeated"] = false
		var rng := RandomNumberGenerator.new()
		rng.seed = 42
		var boss := EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), HauptDungeon.stufe(ebene), rng)
		boss.is_boss = true
		gs.pending_battle = {"enemy_id": -1, "is_boss": true, "enemies": [boss] as Array[Combatant], "ueberraschung": 0}
		var szene: Node = load("res://scenes/battle/battle_scene.tscn").instantiate()
		root.add_child(szene)
		await _bilder(8)
		boss.hp = 0
		szene.battle.is_over = true
		szene.battle.battle_ended.emit(true)
		var fenster: Node = szene.get_children().filter(func(k: Node) -> bool: return k is CenterContainer).back()
		var da := _label_texte(fenster).any(func(t: String) -> bool: return t.begins_with(Loc.pick("Essenz:", "Essence:")))
		_check(gs.echo_siege(nummer) == vorher + 1 and da == bringt_eine and gs.boss_wahlen.is_empty(),
			"Sieg Nummer %d: %s Essenz, keine weitere Wahl" % [vorher + 1, "eine" if bringt_eine else "keine"])
		szene.queue_free()
		gs.pending_battle = {}
		gs.kampf_abschluss = Callable()
		await _bilder(2)


## Vier Helden mit langen Namen steigen auf und bekommen einen Skill-Slot: Die
## Level-Seite passt ins Bild, keine Zeile ist abgeschnitten, ihre Liste kommt
## zur Ruhe.
func _test_aufstieg_passt(gs: Node) -> void:
	print("Kampfszene: Level-Seite mit langen Namen:")
	for groesse: Array in [FENSTER[0], FENSTER[6]]:
		_fenster(groesse[1], groesse[2])
		for sprache in ["de", "en"]:
			Loc.set_language(sprache)
			var wer := "%s, %s" % [groesse[0], sprache]
			var party: Array[Combatant] = TestContent.make_party()
			for i in party.size():
				party[i].display_name = "Friederike Sonnenwald-Übermut %d" % (i + 1)
				while party[i].level < 4:
					party[i].gain_xp(party[i].xp_to_next() - party[i].xp)
				party[i].xp = party[i].xp_to_next() - 1
			var rng := RandomNumberGenerator.new()
			rng.seed = 29
			gs.party = party
			gs.start_run()
			gs.current_run["card"] = TestContent.karte(29, 5)
			gs.pending_battle = {"enemy_id": 3, "is_boss": false, "ueberraschung": 0,
				"enemies": [EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 5, rng)] as Array[Combatant]}
			var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
			root.add_child(szene)
			await _bilder(4)
			szene.battle.is_over = true
			szene.battle.battle_ended.emit(true)
			await _bilder(4)
			var weiter := root.gui_get_focus_owner() as Button
			_check(weiter != null and weiter.text == Loc.pick("Weiter »", "Next »"), "%s: erst die Beute" % wer)
			var fenster: Control = szene.get_children().filter(func(k: Node) -> bool: return k is CenterContainer).back()
			# Bis 2026-12-22 fand die Liste der Level-Seite auf Englisch keine Ruhe (Absturz).
			var schritte := [0]
			for liste in fenster.find_children("*", "ScrollContainer", true, false):
				(liste as Control).minimum_size_changed.connect(func() -> void: schritte[0] += 1)
			if weiter != null:
				weiter.pressed.emit()
			await _bilder(4)
			_check(schritte[0] < 8, "%s: die Liste kommt zur Ruhe (%d Anpassungen)" % [wer, schritte[0]])
			var tafel: Control = fenster.get_child(0)
			var bild := root.get_visible_rect()
			_check(bild.encloses(tafel.get_global_rect()), "%s: das Fenster ist im Bild (%s)" % [wer, tafel.get_global_rect()])
			var slot := Loc.pick("+1 Skill-Slot", "+1 skill slot")
			var zeilen := 0
			var schmal: Array[String] = []
			for label in tafel.find_children("*", "Label", true, false):
				var l := label as Label
				if not l.is_visible_in_tree():
					continue
				zeilen += 1 if l.text.contains(slot) else 0
				if l.size.x + 0.5 < l.get_minimum_size().x or l.get_global_rect().position.x < tafel.get_global_rect().position.x \
						or l.get_global_rect().end.x > tafel.get_global_rect().end.x:
					schmal.append(l.text.left(40))
			_check(zeilen == party.size() and schmal.is_empty(), "%s: vier Aufstiege mit Skill-Slot, keine Zeile zu breit %s" % [wer, schmal])
			szene.queue_free()
			gs.pending_battle = {}
			gs.kampf_abschluss = Callable()
			gs.clear_run()
			await _bilder(2)
	Loc.set_language("de")
	_fenster(FENSTER[0][1])
	await _bilder(2)


## Druck oder Loslassen einer Menü-Aktion, zugestellt über das Fenster wie
## von Tastatur oder Gamepad.
func _aktion(name: StringName, gedrueckt := true) -> void:
	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = gedrueckt
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _tippen(name: StringName) -> void:
	_aktion(name)
	_aktion(name, false)


## Text des fokussierten Knopfs ("" ohne Fokus auf einem Knopf).
func _fokus_text() -> String:
	var fokus := root.gui_get_focus_owner()
	return (fokus as Button).text if fokus is Button else ""


## Überschrift des offenen Befehlsmenüs.
## Steht unter der laufenden Runde „E halten: …“ (battle_scene._resolve_round)?
func _halten_hinweis(szene: Node) -> bool:
	for kind in szene._action_box.get_children():
		if kind is Label and not kind.is_queued_for_deletion() \
				and (kind as Label).text in ["E drücken und halten: Ablauf beschleunigen", "Press and hold E: speed up"]:
			return true
	return false


func _kopf_text(szene: Node) -> String:
	for kind in szene._action_box.get_children():
		if kind is Label and not kind.is_queued_for_deletion():
			return (kind as Label).text
	return ""


func _test_skill(name: String, bausteine: Array) -> Skill:
	var skill := Skill.new()
	skill.display_name = name
	for id in bausteine:
		skill.blocks.append(BlockLibrary.get_block(id))
	return skill


## Kampf gegen drei Wölfe, die nicht fallen.
func _menue_kampf(gs: Node, party: Array[Combatant], ueberraschung := Battle.KEINE_UEBERRASCHUNG) -> Node:
	gs.party = party
	gs.current_run = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var gegner: Array[Combatant] = []
	for i in 3:
		var wolf := EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 1, rng)
		wolf.max_hp = 100000
		wolf.hp = wolf.max_hp
		gegner.append(wolf)
	gs.pending_battle = {"enemy_id": -1, "is_boss": false, "enemies": gegner, "ueberraschung": ueberraschung}
	var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
	root.add_child(szene)
	return szene


func _auffrischen(party: Array[Combatant]) -> void:
	for held in party:
		held.hp = held.max_hp
		held.mp = held.max_mp


## Alle noch offenen Helden verteidigen; mit dem letzten Befehl beginnt die Runde.
func _alle_verteidigen(szene: Node) -> void:
	while not szene._pending_local.is_empty():
		szene._set_plan(szene._pending_local[0], {"kind": "defend"})


## Wartet, bis die Runde abgewickelt ist und die nächste Befehlsphase steht.
func _runde_abwarten(szene: Node) -> bool:
	var ende := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < ende:
		if not szene._resolving and szene._active != null:
			await _bilder(2)  # Startfokus kommt am Ende des Bilds
			return true
		await process_frame
	return false


## Befehlsphase mit der Tastatur: Startfokus in jedem Menü, Abbrechen-Taste,
## Zeiger-Gedächtnis je Held (nur Startfokus, nie eine bestätigte Wahl) und
## die Lesepause der Runde, die die Bestätigen-Taste abkürzt.
func _test_kampfmenue(gs: Node) -> void:
	var einstellungen: Node = root.get_node(^"Settings")
	var merken_vorher: bool = einstellungen.zeiger_merken
	einstellungen.zeiger_merken = true
	gs.first_time("kampf")  # das Hinweisfenster des ersten Kampfs ist hier nicht Thema
	var traenke = load("res://scripts/data/consumable_library.gd")
	var manatrank: ConsumableDef = traenke.get_def(&"manatrank")
	var heiltrank: ConsumableDef = traenke.get_def(&"heiltrank")
	var party: Array[Combatant] = TestContent.make_party()
	var held: Combatant = party[0]
	# Jeder nutzt nur das eigene Inventar: Held 1 und Held 4 tragen Tränke.
	for traeger: Combatant in [party[0], party[3]]:
		for id in [&"manatrank", &"heiltrank", &"heiltrank", &"heiltrank"]:
			traeger.item_einstecken(id)
	var hieb := _test_skill("Testhieb", [&"src_weapon"])
	var feuer := _test_skill("Testfeuer", [&"src_spell", &"elem_fire"])
	var heilung := _test_skill("Testheilung", [&"src_spell", &"form_ally"])
	held.peak_level = 20  # drei Skill-Slots
	held.skills = [hieb, feuer, heilung]
	party[2].skills = [heilung]
	for mitglied in party:
		mitglied.max_hp = 100000  # niemand fällt: in jeder Befehlsphase wählen alle vier
	_auffrischen(party)
	var szene := _menue_kampf(gs, party)
	await _bilder(3)
	var gegner: Array[Combatant] = szene.battle.enemies
	var box: Control = szene._action_box
	var befehl_kopf := Loc.pick("Befehl für %s", "Command for %s") % held.display_name
	var angriff := Loc.pick("Angriff", "Attack")

	print("Kampfmenü: Startfokus in Item-Menü, Item-Zielwahl und Verbündeten-Auswahl:")
	_check(szene._active == held and _fokus_text() == angriff, "frischer Kampf: Fokus auf „Angriff“")
	szene._show_item_menu()
	await _bilder(2)
	var fokus := root.gui_get_focus_owner()
	_check(fokus is Button and fokus.get_parent() == box and _fokus_text().begins_with(manatrank.display_name),
		"Item-Menü: Fokus auf dem ersten Trank („%s“)" % _fokus_text())
	szene._show_item_targets(heiltrank)
	await _bilder(2)
	fokus = root.gui_get_focus_owner()
	_check(fokus is Button and fokus.get_parent() == box and _fokus_text().begins_with(held.display_name),
		"Item-Zielwahl: Fokus auf dem ersten Verbündeten („%s“)" % _fokus_text())
	_check(_kopf_text(szene) == Loc.pick("%s auf wen?", "%s on whom?") % heiltrank.display_name,
		"Item-Zielwahl: Überschrift über Loc.pick („%s“)" % _kopf_text(szene))

	print("Kampfmenü: Abbrechen-Taste in Untermenüs und Zielwahl:")
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(_kopf_text(szene) == Loc.pick("Item wählen", "Choose an item")
		and _fokus_text().begins_with(manatrank.display_name), "Abbrechen in der Item-Zielwahl: zurück ins Item-Menü")
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(_kopf_text(szene) == befehl_kopf and _fokus_text() == angriff, "Abbrechen im Item-Menü: zurück zu den Befehlen")
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(_kopf_text(szene) == befehl_kopf and szene._active == held and szene._plans.is_empty(),
		"Abbrechen in der Befehlsebene ohne gewählten Helden: nichts passiert")
	szene._begin_ally_selection(heilung)
	await _bilder(2)
	fokus = root.gui_get_focus_owner()
	_check(fokus is Button and fokus.get_parent() == box and _fokus_text().begins_with(held.display_name),
		"Verbündeten-Auswahl: Fokus auf dem ersten Verbündeten („%s“)" % _fokus_text())
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(_kopf_text(szene) == befehl_kopf, "Abbrechen in der Verbündeten-Auswahl: zurück zu den Befehlen")
	szene._begin_target_selection(null)
	await _bilder(2)
	var vorschau: Label = szene._panels[gegner[0]]["preview"]
	_check(szene._selecting_target and not vorschau.text.is_empty()
		and root.gui_get_focus_owner() == szene._enemy_buttons[gegner[0]], "Zielwahl offen: Vorschau da, Fokus auf dem ersten Gegner")
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(not szene._selecting_target and vorschau.text.is_empty()
		and (szene._enemy_buttons[gegner[0]] as Button).disabled and _kopf_text(szene) == befehl_kopf,
		"Abbrechen in der Zielwahl: Vorschauen weg, Gegner gesperrt, zurück zu den Befehlen")
	# Während der Runde und im Ergebnisfenster gibt es nichts abzubrechen.
	var skill_kopf := Loc.pick("Skill wählen", "Choose a skill")
	szene._show_skill_menu()
	await _bilder(2)
	szene._resolving = true
	_tippen(&"ui_cancel")
	await _bilder(2)
	szene._resolving = false
	_check(_kopf_text(szene) == skill_kopf, "Abbrechen während der Rundenabwicklung: nichts passiert")
	szene.battle.is_over = true
	_tippen(&"ui_cancel")
	await _bilder(2)
	szene.battle.is_over = false
	_check(_kopf_text(szene) == skill_kopf, "Abbrechen nach Kampfende (Ergebnisfenster): nichts passiert")
	# Ein Fenster über dem Menü hält die Tastatur bei sich.
	load("res://scripts/ui/ui_theme.gd").show_hint(szene, "Test", "Test")
	await _bilder(2)
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(_kopf_text(szene) == skill_kopf, "Abbrechen unter einem offenen Hinweisfenster: nichts passiert")
	var ok := root.gui_get_focus_owner() as Button
	_check(ok != null and ok.text == "OK", "Hinweisfenster hält den Fokus")
	if ok != null:
		ok.pressed.emit()
	await _bilder(2)
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(_kopf_text(szene) == befehl_kopf, "Abbrechen im Skill-Menü: zurück zu den Befehlen")
	# Ein Hinweisfenster über der laufenden Runde (erster Kampf als Hinterhalt):
	# Die Bestätigen-Taste gehört seinem Knopf und kürzt dabei keine Pause ab.
	szene._resolving = true
	load("res://scripts/ui/ui_theme.gd").show_hint(szene, "Test", "Test")
	await _bilder(2)
	ok = root.gui_get_focus_owner() as Button
	_check(ok != null and ok.text == "OK", "Hinweisfenster über der laufenden Runde hält den Fokus")
	_tippen(&"ui_accept")
	await _bilder(2)
	_check(not is_instance_valid(ok), "Bestätigen während der Runde schließt das Hinweisfenster")
	_check(not szene._weiter_gedrueckt and not szene._weiter_gehalten,
		"der Druck auf den Knopf des Fensters kürzt keine Lesepause ab")
	if is_instance_valid(ok):
		ok.pressed.emit()  # nur im Fehlerfall: Fenster trotzdem schließen
		await _bilder(2)
	szene._weiter_gedrueckt = false
	szene._weiter_gehalten = false
	szene._resolving = false
	# Befehlsebene: „Befehl ändern“ für den zuletzt gewählten Helden.
	szene._set_plan(held, {"kind": "defend"})
	await _bilder(2)
	_check(szene._active == party[1], "nach dem ersten Befehl ist der zweite Held dran")
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(szene._active == held and not szene._plans.has(held), "Abbrechen in der Befehlsebene: „Befehl ändern“")

	print("Kampfmenü: Zeiger-Gedächtnis je Held:")
	# Runde 1: Held 1 Skill 2 auf Gegner 2, Held 2 verteidigt, Held 3 heilt
	# Held 4, Held 4 gibt Held 3 einen Heiltrank.
	szene._show_skill_menu()
	szene._on_skill_pressed(feuer)
	szene._on_enemy_clicked(gegner[1])
	szene._set_plan(party[1], {"kind": "defend"})
	szene._on_skill_pressed(heilung)
	szene._plan_action(heilung, party[3])
	szene._show_item_targets(heiltrank)
	szene._use_item_on(heiltrank, party[2])
	_check(szene._resolving, "alle Befehle stehen: die Runde läuft")
	Engine.time_scale = 20.0  # die Lesepausen des Tests kurz halten
	_check(await _runde_abwarten(szene), "Runde 1 abgewickelt, Befehlsphase 2 steht")
	_auffrischen(party)
	_check(szene._active == held and _fokus_text().begins_with("Skills"),
		"Held 1: Fokus auf „Skills“ („%s“)" % _fokus_text())
	szene._show_skill_menu()
	await _bilder(2)
	_check(_fokus_text().begins_with(feuer.display_name), "Skill-Menü: Fokus auf dem letzten Skill („%s“)" % _fokus_text())
	szene._on_skill_pressed(feuer)
	await _bilder(2)
	_check(root.gui_get_focus_owner() == szene._enemy_buttons[gegner[1]], "Zielwahl: Fokus auf dem letzten Ziel (Gegner 2)")
	_check(szene._plans.is_empty() and szene._pending_local.size() == 4,
		"vorgewählt ist nur der Fokus: kein Befehl ist bestätigt")
	# Gegenprobe: das gemerkte Ziel ist gefallen.
	_tippen(&"ui_cancel")
	gegner[1].hp = 0
	szene._begin_target_selection(feuer)
	await _bilder(2)
	_check(root.gui_get_focus_owner() == szene._enemy_buttons[gegner[0]], "gemerktes Ziel tot: Fokus auf dem ersten lebenden Gegner")
	gegner[1].hp = gegner[1].max_hp
	_tippen(&"ui_cancel")
	# Gegenprobe: für den gemerkten Skill fehlen die MP.
	var kosten_feuer := feuer.get_mp_cost(held)
	_check(kosten_feuer > hieb.get_mp_cost(held), "Testaufbau: der Zauber kostet mehr MP als der Hieb")
	held.mp = kosten_feuer - 1
	szene._show_actions(held)
	await _bilder(2)
	_check(_fokus_text() == angriff, "gemerkter Skill ohne MP: Fokus wieder auf „Angriff“ („%s“)" % _fokus_text())
	szene._show_skill_menu()
	await _bilder(2)
	_check(_fokus_text().begins_with(hieb.display_name), "Skill-Menü ohne MP: Fokus auf dem ersten nutzbaren Skill („%s“)" % _fokus_text())
	held.mp = held.max_mp
	# Gegenprobe: der gemerkte Skill liegt nicht mehr in den Slots.
	held.skills = [hieb, heilung]
	szene._show_actions(held)
	await _bilder(2)
	_check(_fokus_text() == angriff, "gemerkter Skill nicht mehr vorhanden: Fokus auf „Angriff“")
	held.skills = [hieb, feuer, heilung]
	# Gegenprobe: Der Held ist verstummt, der Kampf würde den gemerkten Zauber ablehnen.
	held.add_status(Enums.Status.SCHWEIGEN, 2, 0)
	szene._show_actions(held)
	await _bilder(2)
	var stumm_befehl := _fokus_text()
	szene._show_skill_menu()
	await _bilder(2)
	_check(stumm_befehl == angriff and _fokus_text().begins_with(hieb.display_name),
		"verstummt: Fokus auf „Angriff“, im Skill-Menü nicht auf dem gemerkten Zauber („%s“, „%s“)"
		% [stumm_befehl, _fokus_text()])
	for eintrag in held.statuses.duplicate():
		if int(eintrag["status"]) == Enums.Status.SCHWEIGEN:
			held.statuses.erase(eintrag)
	# Gegenprobe: Schalter „Zeiger merken“ aus.
	einstellungen.zeiger_merken = false
	szene._show_actions(held)
	await _bilder(2)
	var aus_befehl := _fokus_text()
	szene._show_skill_menu()
	await _bilder(2)
	var aus_skill := _fokus_text()
	szene._begin_target_selection(feuer)
	await _bilder(2)
	_check(aus_befehl == angriff and aus_skill.begins_with(hieb.display_name)
		and root.gui_get_focus_owner() == szene._enemy_buttons[gegner[0]],
		"Schalter aus: Angriff, erster Skill, erster Gegner („%s“, „%s“)" % [aus_befehl, aus_skill])
	_tippen(&"ui_cancel")
	einstellungen.zeiger_merken = true
	# Die anderen Helden: Verteidigen, Heil-Skill auf Held 4, Heiltrank auf Held 3.
	szene._set_plan(held, {"kind": "defend"})
	await _bilder(2)
	_check(szene._active == party[1] and _fokus_text() == Loc.pick("Verteidigen", "Defend"),
		"Held 2: Fokus auf „Verteidigen“ („%s“)" % _fokus_text())
	szene._set_plan(party[1], {"kind": "defend"})
	await _bilder(2)
	_check(szene._active == party[2] and _fokus_text().begins_with("Skills"), "Held 3: Fokus auf „Skills“ („%s“)" % _fokus_text())
	szene._on_skill_pressed(heilung)
	await _bilder(2)
	_check(_fokus_text().begins_with(party[3].display_name),
		"Verbündeten-Auswahl: Fokus auf dem letzten Ziel („%s“)" % _fokus_text())
	szene._set_plan(party[2], {"kind": "defend"})
	await _bilder(2)
	_check(szene._active == party[3] and _fokus_text() == "Item", "Held 4: Fokus auf „Item“ („%s“)" % _fokus_text())
	szene._show_item_menu()
	await _bilder(2)
	_check(_fokus_text().begins_with(heiltrank.display_name), "Item-Menü: Fokus auf dem letzten Trank („%s“)" % _fokus_text())
	szene._show_item_targets(heiltrank)
	await _bilder(2)
	_check(_fokus_text().begins_with(party[2].display_name), "Item-Zielwahl: Fokus auf dem letzten Ziel („%s“)" % _fokus_text())

	print("Kampfmenü: Lesepause der Runde, abkürzbar mit der Bestätigen-Taste:")
	# Ohne Taste: jede Pause läuft ganz.
	var vor: Dictionary = szene._pausen.duplicate()
	_alle_verteidigen(szene)
	_check(_halten_hinweis(szene), "die laufende Runde nennt „E halten“")
	_check(await _runde_abwarten(szene), "Runde ohne Taste abgewickelt")
	_check(not _halten_hinweis(szene), "in der Befehlsphase ist der Hinweis weg")
	var alle: int = szene._pausen["alle"] - vor["alle"]
	var gekuerzt: int = szene._pausen["gekuerzt"] - vor["gekuerzt"]
	_check(alle >= 2 and gekuerzt == 0, "ohne Taste: %d Pausen, keine abgekürzt (%d)" % [alle, gekuerzt])
	# Taste in jedem Bild getippt: jede Pause endet vorzeitig. Halbes Tempo,
	# damit auch bei einem Ruckler keine Pause schon von selbst abläuft.
	_auffrischen(party)
	Engine.time_scale = 0.5
	vor = szene._pausen.duplicate()
	_alle_verteidigen(szene)
	var ende := Time.get_ticks_msec() + 60000
	while szene._resolving and Time.get_ticks_msec() < ende:
		_tippen(&"ui_accept")
		await process_frame
	alle = szene._pausen["alle"] - vor["alle"]
	gekuerzt = szene._pausen["gekuerzt"] - vor["gekuerzt"]
	_check(alle >= 2 and gekuerzt == alle, "Taste getippt: alle %d Pausen abgekürzt (%d)" % [alle, gekuerzt])
	await _bilder(2)
	_check(not szene._resolving and szene._active == held and szene._plans.is_empty(),
		"danach steht die Befehlsphase, kein Befehl ist bestätigt")
	# Der nächste Druck gleich nach einer abgekürzten Pause bestätigt nichts.
	_check(szene._bestaetigen_gesperrt_bis > 0, "abgekürzte Pause sperrt die Bestätigen-Taste kurz")
	szene._bestaetigen_gesperrt_bis = Time.get_ticks_msec() + 60000
	_tippen(&"ui_accept")
	await _bilder(2)
	_check(szene._plans.is_empty() and szene._active == held and not szene._selecting_target,
		"Druck in der Sperrzeit: kein Befehl ausgelöst")
	szene._bestaetigen_gesperrt_bis = 0
	_tippen(&"ui_accept")
	await _bilder(2)
	_check(String(szene._plans.get(held, {}).get("kind", "")) == "defend" and szene._active == party[1],
		"nach der Sperrzeit bestätigt die Taste wieder (vorgewählt: Verteidigen)")
	# Taste gehalten: jede Pause der Runde endet vorzeitig.
	_auffrischen(party)
	vor = szene._pausen.duplicate()
	_alle_verteidigen(szene)
	await process_frame
	_aktion(&"ui_accept")
	_check(await _runde_abwarten(szene), "Runde mit gehaltener Taste abgewickelt")
	_aktion(&"ui_accept", false)
	alle = szene._pausen["alle"] - vor["alle"]
	gekuerzt = szene._pausen["gekuerzt"] - vor["gekuerzt"]
	_check(alle >= 2 and gekuerzt == alle, "Taste gehalten: alle %d Pausen abgekürzt (%d)" % [alle, gekuerzt])
	_check(szene._plans.is_empty() and szene._active == held, "gehaltene Taste bestätigt in der Befehlsphase nichts")
	# Mit mitkämpfenden Gästen bleibt jede Pause ganz.
	_auffrischen(party)
	szene._coop_fighters = [77]
	Engine.time_scale = 20.0
	vor = szene._pausen.duplicate()
	_alle_verteidigen(szene)
	_check(not _halten_hinweis(szene), "mit Mitspielern fehlt der Hinweis „E halten“")
	ende = Time.get_ticks_msec() + 60000
	while szene._resolving and Time.get_ticks_msec() < ende:
		_tippen(&"ui_accept")
		await process_frame
	alle = szene._pausen["alle"] - vor["alle"]
	gekuerzt = szene._pausen["gekuerzt"] - vor["gekuerzt"]
	_check(alle >= 2 and gekuerzt == 0, "mit Mitspielern: %d Pausen, keine abgekürzt (%d)" % [alle, gekuerzt])
	szene._coop_fighters = []
	szene.queue_free()
	gs.pending_battle = {}
	await _bilder(2)

	print("Kampfmenü: das Zeiger-Gedächtnis beginnt in jedem Kampf neu:")
	_auffrischen(party)
	szene = _menue_kampf(gs, party)
	await _bilder(3)
	_check(szene._zeiger.is_empty() and szene._active == held and _fokus_text() == angriff,
		"neuer Kampf, dieselben Helden: Fokus auf „Angriff“ („%s“)" % _fokus_text())
	szene.queue_free()
	gs.pending_battle = {}
	einstellungen.zeiger_merken = merken_vorher
	await _bilder(2)


## Kampfende mitten in der Runde: Wer Lesepausen mit der Bestätigen-Taste
## wegdrückt, löst mit dem nächsten Druck nicht den Knopf des Ergebnisfensters
## aus — die kurze Sperre der Taste gilt auch dort.
func _test_kampfende_taste(gs: Node) -> void:
	print("Kampfende: eine weggedrückte Lesepause löst im Ergebnisfenster nichts aus:")
	var party: Array[Combatant] = TestContent.make_party()
	for mitglied in party:
		mitglied.max_hp = 100000  # niemand fällt
	_auffrischen(party)
	var szene := _menue_kampf(gs, party)
	await _bilder(3)
	# Ohne Dungeon-Bezug (wie der Testkampf aus dem Menü): kein Lauf, keine
	# Beute, der Abschluss-Knopf heißt „Zurück zum Menü“.
	szene._dungeon_context = {}
	Engine.time_scale = 1.0
	for wolf: Combatant in szene.battle.enemies:
		wolf.hp = 1
	var gekuerzt_vorher: int = szene._pausen["gekuerzt"]
	# Alle greifen an; während die Runde läuft, wird die Taste in jedem Bild getippt.
	var ende := Time.get_ticks_msec() + 60000
	while not szene.battle.is_over and Time.get_ticks_msec() < ende:
		if szene._resolving:
			_tippen(&"ui_accept")
		else:
			while not szene._pending_local.is_empty():
				szene._set_plan(szene._pending_local[0], {"kind": "attack", "target": szene.battle.enemies[0]})
		await process_frame
	var gekuerzt: int = szene._pausen["gekuerzt"] - gekuerzt_vorher
	_check(szene.battle.is_over and gekuerzt > 0,
		"der letzte Gegner fällt in einer Runde mit weggedrückten Pausen (%d abgekürzt)" % gekuerzt)
	# Der letzte Schlag ist erst zu sehen, dann kommt das Fenster.
	var anzeige: GDScript = load("res://scripts/ui/kampf_ui.gd")  # erst jetzt: braucht die Autoloads
	_check(szene._ergebnis_verzug >= anzeige.LETZTER_SCHLAG and root.gui_get_focus_owner() == null,
		"das Ergebnisfenster wartet auf den letzten Schlag")
	anzeige.banner(szene, "Test", Color.WHITE)
	ende = Time.get_ticks_msec() + 8000
	while root.gui_get_focus_owner() == null and Time.get_ticks_msec() < ende:
		await process_frame
	await _bilder(2)  # der Fokus des Ergebnisfensters kommt am Ende des Bilds
	_check(szene.get_children().filter(func(k: Node) -> bool: return k.is_in_group(anzeige.BANNER_GRUPPE)).is_empty(),
		"mit dem Ergebnisfenster verschwinden die Banner")
	var knopf := root.gui_get_focus_owner() as Button
	_check(knopf != null and knopf.text == Loc.pick("Zurück zum Menü", "Back to menu"),
		"das Ergebnisfenster steht, Fokus auf „Zurück zum Menü“")
	if knopf != null:
		# Der Knopf würde die Szene wechseln: Im Test zählt er nur.
		for verbindung in knopf.pressed.get_connections():
			knopf.pressed.disconnect(verbindung["callable"])
		var ausgeloest := [0]
		knopf.pressed.connect(func() -> void: ausgeloest[0] += 1)
		szene._bestaetigen_gesperrt_bis = Time.get_ticks_msec() + 60000
		_tippen(&"ui_accept")
		await _bilder(2)
		_check(ausgeloest[0] == 0 and root.gui_get_focus_owner() == knopf,
			"Druck in der Sperrzeit: der Knopf des Ergebnisfensters löst nicht aus (%d)" % ausgeloest[0])
		szene._bestaetigen_gesperrt_bis = 0
		_tippen(&"ui_accept")
		await _bilder(2)
		_check(ausgeloest[0] == 1, "nach der Sperrzeit bestätigt die Taste wieder (%d)" % ausgeloest[0])
	szene.queue_free()
	gs.pending_battle = {}
	await _bilder(2)
	# Das Fenster kann auch ohne weggedrückte Pause mitten in der Runde
	# erscheinen (Tod durch Brand am Zugbeginn, Druck während der Effekte):
	# Es setzt die Sperre selbst. Mit Mitspielern gibt es nichts wegzudrücken.
	for mit_gast: bool in [false, true]:
		_auffrischen(party)
		szene = _menue_kampf(gs, party)
		await _bilder(3)
		szene._dungeon_context = {}
		if mit_gast:
			szene._coop_fighters = [77]
		szene._bestaetigen_gesperrt_bis = 0
		var jetzt := Time.get_ticks_msec()
		szene._on_battle_ended(true)
		if mit_gast:
			_check(szene._bestaetigen_gesperrt_bis == 0, "mit Mitspielern: das Ergebnisfenster sperrt die Taste nicht")
		else:
			_check(szene._bestaetigen_gesperrt_bis >= jetzt + int(szene.BESTAETIGEN_SPERRE_MS),
				"das Ergebnisfenster sperrt die Bestätigen-Taste kurz, auch ohne weggedrückte Pause")
		szene._coop_fighters = []
		szene.queue_free()
		gs.pending_battle = {}
		await _bilder(2)


## Tastendruck ohne Belegung, zugestellt wie von der Tastatur (über das
## Fenster, also auch an den Autoload Fokus): ab da gilt „zuletzt Taste“.
func _taste() -> void:
	for gedrueckt in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_F15
		ev.physical_keycode = KEY_F15
		ev.pressed = gedrueckt
		Input.parse_input_event(ev)
	Input.flush_buffered_events()


## Wartet die Verzögerung der Tooltip-Tafel ab (echte Zeit, wie die Tafel).
func _tafel_abwarten(ui_theme: Variant) -> void:
	await create_timer(ui_theme.FOKUS_TAFEL_VERZUG + 0.2, true, false, true).timeout
	await process_frame


## Die sichtbare Tooltip-Tafel (null = keine).
func _fokus_tafel(ui_theme: Variant) -> PanelContainer:
	var ebene: Variant = ui_theme._tafel
	if not is_instance_valid(ebene) or (ebene as Node).is_queued_for_deletion() or not (ebene as CanvasLayer).visible:
		return null
	return (ebene as Node).get_child(0) as PanelContainer


## Text der Tafel in einer Zeile ("~" = keine Tafel) — der Umbruch der Tafel
## zählt beim Vergleich nicht.
func _tafel_text(ui_theme: Variant) -> String:
	var tafel := _fokus_tafel(ui_theme)
	return "~" if tafel == null else _einzeilig((tafel.get_child(0) as Label).text)


func _einzeilig(text: String) -> String:
	return text.strip_edges().replace("\n", " ")


## Liegt die Tafel im Bild, ohne eines der Elemente zu verdecken? ("" = ja)
func _tafel_verdeckt(ui_theme: Variant, elemente: Array) -> String:
	var tafel := _fokus_tafel(ui_theme)
	if tafel == null:
		return "keine Tafel"
	var feld := tafel.get_global_rect()
	if not root.get_visible_rect().encloses(feld):
		return "nicht im Bild %s" % feld
	for element in elemente:
		if element != null and feld.intersects((element as Control).get_global_rect()):
			return "verdeckt %s %s (Tafel %s)" % [(element as Control).get_class(), (element as Control).get_global_rect(), feld]
	return ""


## Tastatur im Kampf: Skill-Details, Trankbeschreibung und Gegner-Infos stehen
## als Tafel am vorgewählten Fokus (Zeiger-Gedächtnis) und verschwinden beim
## Abbrechen. Mit der Maus erscheint keine Tafel.
func _test_fokus_tafel(gs: Node) -> void:
	print("Kampfmenü: Tooltip-Tafel am Tastaturfokus:")
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	var einstellungen: Node = root.get_node(^"Settings")
	var merken_vorher: bool = einstellungen.zeiger_merken
	einstellungen.zeiger_merken = true
	gs.first_time("kampf")
	var heiltrank: ConsumableDef = load("res://scripts/data/consumable_library.gd").get_def(&"heiltrank")
	var party: Array[Combatant] = TestContent.make_party()
	var held: Combatant = party[0]
	for i in 3:
		held.item_einstecken(&"heiltrank")
	var hieb := _test_skill("Testhieb", [&"src_weapon"])
	var feuer := _test_skill("Testfeuer", [&"src_spell", &"elem_fire"])
	held.peak_level = 20
	held.skills = [hieb, feuer]
	_auffrischen(party)
	var szene := _menue_kampf(gs, party)
	await _bilder(3)
	var gegner: Array[Combatant] = szene.battle.enemies
	var spalte: Control = szene._action_box.get_parent().get_parent()
	_check(szene._active == held and spalte is ScrollContainer, "Testaufbau: Held 1 ist dran, Befehlsspalte gefunden")

	# Maus: der Startfokus der Menüs zeigt keine Tafel.
	var klick := InputEventMouseButton.new()
	klick.button_index = MOUSE_BUTTON_LEFT
	klick.pressed = true
	ui_theme.eingabe_merken(klick)
	szene._show_skill_menu()
	await _tafel_abwarten(ui_theme)
	_check(_fokus_text().begins_with(hieb.display_name) and _tafel_text(ui_theme) == "~",
		"letzte Eingabe Maus: Skill-Menü ohne Tafel")
	_tippen(&"ui_cancel")
	await _bilder(2)

	# Taste: Die Tafel folgt dem vorgewählten Fokus (zuletzt: Feuer auf Gegner 2).
	szene._zeiger_merken(held, {"kind": "skill", "skill": feuer, "target": gegner[1]})
	_taste()
	szene._show_skill_menu()
	await _tafel_abwarten(ui_theme)
	var details: String = kampf_ui.skill_tooltip(feuer, feuer.get_mp_cost(held))
	_check(_fokus_text().begins_with(feuer.display_name) and _tafel_text(ui_theme) == _einzeilig(details),
		"Skill-Menü: Tafel mit den Details des vorgewählten Skills („%s“)" % _tafel_text(ui_theme))
	var verdeckt := _tafel_verdeckt(ui_theme, [root.gui_get_focus_owner(), spalte, szene._enemy_row])
	_check(verdeckt.is_empty(), "Tafel im Bild, Skill-Knopf, Befehlsspalte und Gegnerreihe frei (%s)" % verdeckt)
	szene._on_skill_pressed(feuer)
	await _tafel_abwarten(ui_theme)
	_check(root.gui_get_focus_owner() == szene._enemy_buttons[gegner[1]]
		and _tafel_text(ui_theme) == _einzeilig(szene._enemy_tooltip(gegner[1])),
		"Zielwahl: Tafel mit den Infos des vorgewählten Gegners („%s“)" % _tafel_text(ui_theme).left(60))
	verdeckt = _tafel_verdeckt(ui_theme, [szene._enemy_row, spalte])
	_check(verdeckt.is_empty(), "Tafel im Bild, Gegnerreihe (Schadensvorschau) und Befehlsspalte frei (%s)" % verdeckt)
	# Abbrechen: zurück auf „Skills“ (ohne Tooltip) — die Tafel ist weg.
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(not szene._selecting_target and _tafel_text(ui_theme) == "~", "Abbrechen in der Zielwahl: Tafel weg")
	await _tafel_abwarten(ui_theme)
	_check(_fokus_text().begins_with("Skills") and _tafel_text(ui_theme) == "~",
		"Befehlsebene: „Skills“ hat keinen Tooltip, keine Tafel")
	# „Verteidigen“: Minderung und Dauer; mit Bedachtheit deren Werte.
	for knopf in szene._action_box.get_children():
		if knopf is Button and (knopf as Button).text == Loc.pick("Verteidigen", "Defend"):
			(knopf as Button).grab_focus()
	await _tafel_abwarten(ui_theme)
	_check(_tafel_text(ui_theme) == "Halbiert erlittenen Schaden, vom eigenen Zug bis zum nächsten.",
		"„Verteidigen“: Tafel „%s“" % _tafel_text(ui_theme))
	verdeckt = _tafel_verdeckt(ui_theme, [spalte, szene._enemy_row])
	_check(verdeckt.is_empty(), "Tafel im Bild, Befehlsspalte und Gegnerreihe frei (%s)" % verdeckt)
	# Trankbeschreibung im Item-Menü.
	szene._show_item_menu()
	await _tafel_abwarten(ui_theme)
	_check(_fokus_text().begins_with(heiltrank.display_name) and _tafel_text(ui_theme) == _einzeilig(heiltrank.description),
		"Item-Menü: Tafel mit der Trankbeschreibung („%s“)" % _tafel_text(ui_theme))
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(_tafel_text(ui_theme) == "~", "Abbrechen im Item-Menü: Tafel weg")
	szene.queue_free()
	gs.pending_battle = {}
	einstellungen.zeiger_merken = merken_vorher
	await _bilder(2)


## Co-op-Gast: dieselbe Bedienung in seinen eigenen Menüs, nur für den eigenen
## Helden (Zeiger-Gedächtnis über Slot-Nummer und Netz-ID, Abbrechen-Taste).
func _test_gast_menue(gs: Node) -> void:
	print("Co-op-Kampfansicht: Zeiger-Gedächtnis und Abbrechen-Taste des Gasts:")
	var einstellungen: Node = root.get_node(^"Settings")
	var merken_vorher: bool = einstellungen.zeiger_merken
	einstellungen.zeiger_merken = true
	var netz: Node = root.get_node(^"Net")
	var party: Array[Combatant] = TestContent.make_party()
	var held: Combatant = party[0]
	var hieb := _test_skill("Testhieb", [&"src_weapon"])
	var feuer := _test_skill("Testfeuer", [&"src_spell", &"elem_fire"])
	held.peak_level = 20
	held.skills = [hieb, feuer]
	gs.party = party
	var name_vorher: String = netz._my_hero_name
	netz._my_hero_name = held.display_name
	var szene = load("res://scenes/battle/coop_battle_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	szene._my_name = held.display_name
	var einheit := func(id: int, seite: String, name: String) -> Dictionary:
		return {"id": id, "side": seite, "name": name, "hp": 50, "maxhp": 50, "mp": 99, "maxmp": 99, "alive": true}
	szene._units = {0: einheit.call(0, "p", held.display_name), 1: einheit.call(1, "p", party[1].display_name),
		2: einheit.call(2, "e", "Wolf A"), 3: einheit.call(3, "e", "Wolf B")}
	var angriff := Loc.pick("Angriff", "Attack")
	var befehl_kopf := Loc.pick("Befehl für %s", "Command for %s") % held.display_name
	szene._show_command_menu()
	await _bilder(2)
	_check(_fokus_text() == angriff, "erste Befehlsphase: Fokus auf „Angriff“ („%s“)" % _fokus_text())
	# Skill 2 auf den zweiten Gegner wählen.
	szene._show_skill_menu()
	szene._on_skill_pressed(feuer, 1)
	await _bilder(2)
	var ziel_b: Button = null
	for kind in szene._action_box.get_children():
		if kind is Button and (kind as Button).text.begins_with("Wolf B"):
			ziel_b = kind
	_check(ziel_b != null, "Zielwahl zeigt den zweiten Gegner")
	if ziel_b != null:
		ziel_b.pressed.emit()
	await _bilder(2)
	szene._show_command_menu()  # nächste Befehlsphase („cmd_phase“ vom Host)
	await _bilder(2)
	_check(_fokus_text().begins_with("Skills"), "nächste Befehlsphase: Fokus auf „Skills“ („%s“)" % _fokus_text())
	szene._show_skill_menu()
	await _bilder(2)
	_check(_fokus_text().begins_with(feuer.display_name), "Skill-Menü: Fokus auf dem letzten Skill („%s“)" % _fokus_text())
	# Tastatur: dieselbe Tooltip-Tafel wie beim Host, neben der Befehlsspalte.
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	_taste()
	szene._show_skill_menu()
	await _tafel_abwarten(ui_theme)
	var details: String = load("res://scripts/ui/kampf_ui.gd").skill_tooltip(feuer, feuer.get_mp_cost(held))
	var verdeckt := _tafel_verdeckt(ui_theme, [root.gui_get_focus_owner(), szene._action_box.get_parent().get_parent()])
	_check(_tafel_text(ui_theme) == _einzeilig(details) and verdeckt.is_empty(),
		"Skill-Menü per Tastatur: Tafel mit den Skill-Details neben der Befehlsspalte (%s)" % verdeckt)
	szene._on_skill_pressed(feuer, 1)
	await _bilder(2)
	_check(_fokus_text().begins_with("Wolf B"), "Zielwahl: Fokus auf dem letzten Ziel („%s“)" % _fokus_text())
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(_kopf_text(szene) == befehl_kopf and _fokus_text().begins_with("Skills"),
		"Abbrechen in der Zielwahl: zurück zu den Befehlen")
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(_kopf_text(szene) == befehl_kopf, "Abbrechen in der Befehlsebene: nichts passiert")
	# Gegenproben: Ziel gefallen, MP reichen nicht, Schalter aus.
	szene._units[3]["alive"] = false
	szene._show_enemy_targets({"kind": "skill", "skill": 1})
	await _bilder(2)
	_check(_fokus_text().begins_with("Wolf A"), "gemerktes Ziel tot: Fokus auf dem ersten lebenden Gegner („%s“)" % _fokus_text())
	szene._units[3]["alive"] = true
	szene._units[0]["mp"] = 0
	szene._show_command_menu()
	await _bilder(2)
	_check(_fokus_text() == angriff, "gemerkter Skill ohne MP: Fokus auf „Angriff“ („%s“)" % _fokus_text())
	szene._units[0]["mp"] = 99
	# Verstummt (die Zustände kommen vom Host, als Kommazahlen): Der Kampf
	# würde den gemerkten Zauber ablehnen.
	szene._units[0]["sid"] = [float(Enums.Status.SCHWEIGEN)]
	szene._show_command_menu()
	await _bilder(2)
	var stumm_befehl := _fokus_text()
	szene._show_skill_menu()
	await _bilder(2)
	_check(stumm_befehl == angriff and _fokus_text().begins_with(hieb.display_name),
		"verstummt: Fokus auf „Angriff“, im Skill-Menü nicht auf dem gemerkten Zauber („%s“, „%s“)"
		% [stumm_befehl, _fokus_text()])
	szene._units[0].erase("sid")
	einstellungen.zeiger_merken = false
	szene._show_command_menu()
	await _bilder(2)
	_check(_fokus_text() == angriff, "Schalter aus: Fokus auf „Angriff“ („%s“)" % _fokus_text())
	einstellungen.zeiger_merken = true
	# Items: Der Gast sieht und nutzt nur das Inventar SEINES Helden — weder
	# den eigenen Vorrat noch die Tränke seiner anderen Helden.
	var vorrat_vorher: Dictionary = gs.consumables.duplicate()
	gs.consumables.clear()
	gs.add_consumable(&"belebungselixier", 4)
	party[1].item_einstecken(&"gegengift")
	szene._show_command_menu()
	await _bilder(2)
	var items_knopf: Button = null
	for kind in szene._action_box.get_children():
		if kind is Button and not kind.is_queued_for_deletion() and (kind as Button).text.begins_with("Items"):
			items_knopf = kind
	_check(items_knopf != null and items_knopf.disabled and held.items.is_empty(),
		"Inventar des eigenen Helden leer: „Items“ gesperrt (%s)" % [items_knopf.text if items_knopf else "-"])
	held.item_einstecken(&"heiltrank")
	held.item_einstecken(&"heiltrank")
	szene._show_command_menu()
	await _bilder(2)
	szene._show_item_menu()
	await _bilder(2)
	var item_texte: Array[String] = []
	for kind in szene._action_box.get_children():
		if kind is Button and not kind.is_queued_for_deletion() and not kind.has_meta(&"zurueck"):
			item_texte.append((kind as Button).text)
	var heil_name: String = load("res://scripts/data/consumable_library.gd").get_def(&"heiltrank").display_name
	_check(item_texte == ["%s (×2)" % heil_name], "Item-Menü des Gasts: nur das Inventar seines Helden %s" % [item_texte])
	gs.consumables.clear()
	gs.consumables.merge(vorrat_vorher)
	# Der nächste Kampf in derselben Ansicht beginnt ohne Gedächtnis.
	szene._on_new_battle({"host": "Host", "fighters": [netz.my_hero_name()]})
	_check(szene._zeiger.is_empty(), "neuer Kampf: Gedächtnis leer")
	szene.queue_free()
	netz._my_hero_name = name_vorher
	einstellungen.zeiger_merken = merken_vorher
	await _bilder(2)


## Sonderregeln (Kampfregeln 2026-11-02): gesperrte Befehle fehlen im Menü,
## Pläne von außen werden ersetzt, Polarität wirkt ab Kampfbeginn.
func _knopf_texte(szene: Node) -> Array[String]:
	var texte: Array[String] = []
	for kind in szene._action_box.get_children():
		if kind is Button and not kind.is_queued_for_deletion():
			texte.append((kind as Button).text)
	return texte


## Helden-Inventar im Kampf (Lutz 2026-11-12): Jeder Held nutzt im eigenen
## Zug nur Items aus dem EIGENEN Inventar, auf sich oder einen Verbündeten.
## Der Vorrat zählt im Kampf nicht; der Verbrauch geht aus dem Inventar des
## Helden, der den Trank einsetzt.
func _test_helden_inventar_im_kampf(gs: Node) -> void:
	print("Kampf: Items nur aus dem Inventar des Helden, der dran ist:")
	gs.first_time("kampf")
	var bib = load("res://scripts/data/consumable_library.gd")
	var heil: ConsumableDef = bib.get_def(&"heiltrank")
	var mana: ConsumableDef = bib.get_def(&"manatrank")
	var gift: ConsumableDef = bib.get_def(&"gegengift")
	var vorrat_vorher: Dictionary = gs.consumables.duplicate()
	gs.consumables.clear()
	gs.add_consumable(&"belebungselixier", 5)
	var party: Array[Combatant] = TestContent.make_party()
	var a: Combatant = party[0]
	var b: Combatant = party[1]
	var c: Combatant = party[2]
	for mitglied in party:
		mitglied.max_hp = 100000
	_auffrischen(party)
	for id in [&"heiltrank", &"manatrank", &"heiltrank"]:
		a.item_einstecken(id)
	c.item_einstecken(&"gegengift")
	var szene := _menue_kampf(gs, party)
	await _bilder(3)
	var item_knopf := func() -> Button:
		for kind in szene._action_box.get_children():
			if kind is Button and not kind.is_queued_for_deletion() and (kind as Button).text.begins_with("Item"):
				return kind
		return null
	var menue_texte := func() -> Array[String]:
		var texte: Array[String] = []
		for kind in szene._action_box.get_children():
			if kind is Button and not kind.is_queued_for_deletion() and not kind.has_meta(&"zurueck"):
				texte.append((kind as Button).text)
		return texte
	var knopf_a: Button = item_knopf.call()
	_check(szene._active == a and knopf_a != null and not knopf_a.disabled and knopf_a.text == "Item",
		"Held A trägt Tränke: „Item“ bedienbar")
	szene._show_item_menu()
	await _bilder(2)
	var texte_a: Array[String] = menue_texte.call()
	_check(texte_a == ["%s (×2)" % heil.display_name, "%s (×1)" % mana.display_name],
		"Item-Menü von A: nur sein Inventar, nach Plätzen — weder C's Gegengift noch der Vorrat %s" % [texte_a])
	# A plant einen Heiltrank auf B; B ist dran und trägt nichts.
	b.hp = 1
	szene._set_plan(a, {"kind": "item", "def": heil, "target": b})
	await _bilder(2)
	var knopf_b: Button = item_knopf.call()
	_check(szene._active == b and knopf_b != null and knopf_b.disabled
		and knopf_b.text == Loc.pick("Item (Inventar leer)", "Item (inventory empty)"),
		"Held B trägt nichts: „Item“ gesperrt, der Knopf nennt den Grund (%s)" % [knopf_b.text if knopf_b else "-"])
	szene._show_item_menu()
	await _bilder(2)
	_check((menue_texte.call() as Array).is_empty() and _kopf_text(szene)
		== Loc.pick("Inventar von %s ist leer.", "%s's inventory is empty.") % b.display_name
		and _fokus_text() == Loc.pick("Zurück", "Back"),
		"Item-Menü von B: sachliche Zeile, Fokus auf „Zurück“ („%s“)" % _kopf_text(szene))
	_tippen(&"ui_cancel")
	await _bilder(2)
	_check(_kopf_text(szene) == Loc.pick("Befehl für %s", "Command for %s") % b.display_name,
		"Abbrechen führt zurück zu den Befehlen")
	# Ein Plan von außen (KI-Brücke, Koop) für ein Item, das der Held nicht trägt.
	var von_aussen: Dictionary = szene._plan_from_net(b, {"kind": "item", "item": "gegengift",
		"target": int(szene._net_ids.get(a, -1))})
	_check(String(von_aussen.get("kind", "")) == "defend" and not String(von_aussen.get("fehler", "")).is_empty(),
		"Plan von außen mit einem Item aus fremdem Inventar: abgelehnt (%s)" % von_aussen.get("fehler", ""))
	var eigen: Dictionary = szene._plan_from_net(a, {"kind": "item", "item": "manatrank",
		"target": int(szene._net_ids.get(b, -1))})
	_check(String(eigen.get("kind", "")) == "item", "Plan von außen mit einem Item aus dem eigenen Inventar: angenommen")
	# Ausführen: der Trank kommt aus A's Inventar — nicht aus dem Vorrat, nicht von C.
	szene._execute_plan(a)
	_check(b.hp > 1 and a.items == [&"manatrank", &"heiltrank"] and c.items == [&"gegengift"]
		and gs.consumable_count(&"belebungselixier") == 5 and gs.consumables.size() == 1,
		"Verbrauch aus dem Inventar von A (%s), C und der Vorrat unberührt" % [a.items])
	# Erzwungener Plan ohne das Item: nichts wird verbraucht, niemand geheilt.
	a.add_status(Enums.Status.POISON_DOT, -1, 3)
	szene._plans[b] = {"kind": "item", "def": gift, "target": a}
	szene._execute_plan(b)
	_check(a.has_status(Enums.Status.POISON_DOT) and c.items == [&"gegengift"],
		"B setzt kein Gegengift ein, das nur C trägt")
	# Gast-Held, dessen Spieler getrennt ist (der Host steuert ihn): Sein
	# Inventar bleibt zu — der Gast behielte die Tränke sonst im eigenen Stand.
	c.set_meta(&"guest_peer", 4711)
	szene._plans[c] = {"kind": "item", "def": gift, "target": a}
	szene._execute_plan(c)
	_check(a.has_status(Enums.Status.POISON_DOT) and c.items == [&"gegengift"],
		"Gast-Held ohne Verbindung: der Host nutzt sein Inventar nicht")
	szene._show_actions(c)
	await _bilder(2)
	var knopf_c: Button = item_knopf.call()
	_check(knopf_c != null and knopf_c.disabled
		and knopf_c.text == "Item (%s)" % Loc.pick("Spieler getrennt", "player disconnected"),
		"sein „Item“-Knopf ist gesperrt und nennt den Grund (%s)" % [knopf_c.text if knopf_c else "-"])
	c.remove_meta(&"guest_peer")
	# Der eigene Held: Der Trank geht aus seinem Inventar.
	szene._execute_plan(c)
	_check(not a.has_status(Enums.Status.POISON_DOT) and c.items.is_empty(),
		"C nutzt das Gegengift aus dem eigenen Inventar")
	szene.queue_free()
	gs.pending_battle = {}
	gs.consumables.clear()
	gs.consumables.merge(vorrat_vorher)
	await _bilder(2)


func _regel_kampf(gs: Node, regel: StringName, regel_2 := &"") -> Node:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var karte := TestContent.karte(21, 30)
	karte.sonderregel = regel
	karte.sonderregel_2 = regel_2
	gs.party = TestContent.make_party()
	gs.current_run = {"card": karte, "floor": 0}
	for traeger: Combatant in gs.party:
		traeger.item_einstecken(&"heiltrank")
	var gegner: Array[Combatant] = []
	for i in 2:
		gegner.append(EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 30, rng))
	gegner[0].element_faktoren = {Enums.Element.FIRE: 1.5, Enums.Element.ICE: 0.5}
	gs.pending_battle = {"enemy_id": 999001, "is_boss": false, "enemies": gegner}
	var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
	root.add_child(szene)
	return szene


func _test_sonderregeln_menue(gs: Node) -> void:
	print("Kampfszene: Sonderregeln im Befehlsmenü:")
	var szene := _regel_kampf(gs, Sonderregeln.AUSWEGLOS, Sonderregeln.VERSIEGELT)
	await _bilder(3)
	var texte := _knopf_texte(szene)
	_check(not texte.has(Loc.pick("Fliehen", "Flee")) and not texte.has("Item")
		and texte.has(Loc.pick("Verteidigen", "Defend")), "Ausweglos + Versiegelt: kein Fliehen, kein Item (%s)" % [texte])
	_check(not String(szene.befehl_gesperrt("flee")).is_empty() and not String(szene.befehl_gesperrt("item")).is_empty(),
		"Kampfszene meldet die gesperrten Befehle (auch für die KI-Brücke)")
	var held: Combatant = szene.battle.players[0]
	szene._plans[held] = {"kind": "flee"}
	szene._execute_plan(held)
	_check(not szene.battle.is_over and held.has_status(Enums.Status.GUARD),
		"Fliehen von außen wird zum Verteidigen, der Kampf läuft weiter")
	szene.queue_free()
	await _bilder(2)

	szene = _regel_kampf(gs, Sonderregeln.KAMPFRAUSCH, Sonderregeln.POLARITAET)
	await _bilder(3)
	texte = _knopf_texte(szene)
	_check(not texte.has(Loc.pick("Verteidigen", "Defend")) and texte.has(Loc.pick("Konzentrieren", "Focus"))
		and texte.has(Loc.pick("Fliehen", "Flee")), "Kampfrausch: kein Verteidigen, Konzentrieren bleibt (%s)" % [texte])
	held = szene.battle.players[0]
	szene._plans[held] = {"kind": "focus"}
	szene._execute_plan(held)
	_check(int(held.get_status(Enums.Status.FOCUS).get("potency", 0)) == Sonderregeln.RAUSCH_SCHRITT,
		"Kampfrausch: Konzentrieren gibt +%d %%" % Sonderregeln.RAUSCH_SCHRITT)
	var zweiter: Combatant = szene.battle.players[1]
	szene._plans[zweiter] = {"kind": "defend"}
	szene._execute_plan(zweiter)
	_check(not zweiter.has_status(Enums.Status.GUARD) and zweiter.has_status(Enums.Status.FOCUS),
		"Verteidigen von außen wird zum Konzentrieren")
	var wolf: Combatant = szene.battle.enemies[0]
	_check(is_equal_approx(wolf.element_faktor(Enums.Element.FIRE), 2.0)
		and is_equal_approx(wolf.element_faktor(Enums.Element.ICE), 0.25), "Polarität wirkt ab Kampfbeginn")
	szene.queue_free()
	gs.pending_battle = {}
	gs.current_run = {}
	await _bilder(2)
