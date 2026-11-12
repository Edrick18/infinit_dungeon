extends SceneTree
## Headless-Selbsttest für die prozedurale Sound-Synthese:
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/sound_selftest.gd

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_generation()
	_test_playback()
	_test_kampf_klaenge()
	_test_musik()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Sound-Tests bestanden")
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


func _test_generation() -> void:
	print("Klang-Synthese:")
	var sfx: Node = load("res://autoload/sfx.gd").new()
	var sounds: Dictionary = sfx.generate_all()
	_check(sounds.size() >= 16, "mindestens 16 Klänge im Katalog (%d)" % sounds.size())

	# Alle im Spiel verdrahteten Namen müssen existieren (Tippfehler-Schutz).
	var wired: Array[StringName] = [&"ui_klick", &"bestaetigen", &"fehler",
		&"kampf_start", &"treffer", &"zauber", &"heilung", &"sieg", &"niederlage",
		&"level_up", &"gold", &"truhe", &"trank", &"treppe",
		&"schrein", &"opferstein", &"mimic", &"schmiede", &"kaufen", &"flucht",
		&"tod", &"gegner_besiegt", &"wiederbelebung", &"pfeil", &"ausruesten",
		&"widerstand", &"ausweichen", &"alarm", &"entwarnung", &"boss_auftritt", &"boss_tod"]
	var all_known := true
	for name in wired:
		if not sounds.has(name):
			all_known = false
			printerr("    fehlt: %s" % name)
	_check(all_known, "alle verdrahteten Sound-Namen existieren im Katalog")

	var all_valid := true
	for name in sounds:
		var stream: AudioStreamWAV = sounds[name]
		if stream == null or stream.data.size() < 100 or stream.get_length() <= 0.0:
			all_valid = false
			printerr("    kaputt: %s" % name)
	_check(all_valid, "jeder Klang hat echte Samples und eine Länge > 0")

	var victory: AudioStreamWAV = sounds[&"sieg"]
	var click: AudioStreamWAV = sounds[&"ui_klick"]
	_check(victory.get_length() > click.get_length(),
		"Fanfare ist länger als ein UI-Klick (%.2fs > %.2fs)"
		% [victory.get_length(), click.get_length()])
	# Dungeon-Wachsamkeit: Alarm kurz und zweitönig, Entwarnung noch kürzer als ein Treffer-Nachhall.
	if sounds.has(&"alarm") and sounds.has(&"entwarnung"):
		var alarm: AudioStreamWAV = sounds[&"alarm"]
		var entwarnung: AudioStreamWAV = sounds[&"entwarnung"]
		_check(alarm.get_length() < 0.3 and entwarnung.get_length() < 0.3,
			"Alarm und Entwarnung sind kurz (%.2fs, %.2fs)" % [alarm.get_length(), entwarnung.get_length()])
	# Boss-Inszenierung: Gong mit Nachhall (etwa 1,2 s); der Boss-Tod klingt
	# deutlich länger nach als das Verpuffen eines gewöhnlichen Gegners.
	if sounds.has(&"boss_auftritt") and sounds.has(&"boss_tod"):
		var gong: AudioStreamWAV = sounds[&"boss_auftritt"]
		var boss_tod: AudioStreamWAV = sounds[&"boss_tod"]
		var besiegt: AudioStreamWAV = sounds[&"gegner_besiegt"]
		_check(gong.get_length() >= 1.0 and gong.get_length() <= 1.5,
			"Boss-Auftritt: Gong mit Nachhall, etwa 1,2 s (%.2fs)" % gong.get_length())
		_check(boss_tod.get_length() >= besiegt.get_length() * 3.0,
			"Boss-Tod klingt deutlich länger als ein gewöhnlicher Gegner (%.2fs > %.2fs)"
			% [boss_tod.get_length(), besiegt.get_length()])
	sfx.free()


func _test_playback() -> void:
	print("Abspielen (Headless-Dummy-Treiber):")
	var sfx: Node = load("res://autoload/sfx.gd").new()
	root.add_child(sfx)
	# Darf headless weder crashen noch Fehler werfen — auch bei unbekannten Namen.
	sfx.play(&"treffer")
	sfx.play(&"gibt_es_nicht")
	_check(true, "play() läuft headless durch (bekannte und unbekannte Namen)")
	sfx.bus_anlegen()
	_check(AudioServer.get_bus_index(&"Effekte") >= 0, "Effekte-Bus existiert")
	# Drosselung: derselbe Klang zweimal sofort hintereinander = einmal.
	_check(sfx._drossel_frei(&"block") and not sfx._drossel_frei(&"block"),
		"derselbe Klang innerhalb von %d ms wird nur einmal gespielt" % sfx.MIN_ABSTAND_MS)
	_check(sfx._drossel_frei(&"krit"), "ein anderer Klang darf gleichzeitig spielen")
	sfx.enabled = false
	sfx.play(&"treffer")
	_check(true, "deaktiviert: play() bleibt still statt zu crashen")
	# Umgehängter Knopf (Sieg-Liste, Bildschirm.liste_einbauen): Klick-Klang
	# nur einmal verbunden, kein „already connected“.
	var knopf := Button.new()
	sfx._on_node_added(knopf)
	sfx._on_node_added(knopf)
	_check(knopf.pressed.get_connections().size() == 1, "Klick-Klang auch nach Umhängen nur einmal verbunden")
	knopf.free()
	root.remove_child(sfx)
	sfx.free()


func _test_kampf_klaenge() -> void:
	print("Kampf-Ereignisse » Klänge:")
	var sfx_skript: GDScript = load("res://autoload/sfx.gd")
	var sfx: Node = sfx_skript.new()
	var sounds: Dictionary = sfx.generate_all()
	sfx.free()
	var ereignisse: Array[Dictionary] = [
		{"art": &"waffe"}, {"art": &"waffe", "fern": true}, {"art": &"magie"},
		{"art": &"heilung"}, {"art": &"krit"}, {"art": &"krit", "vernichtend": true},
		{"art": &"block"}, {"art": &"dot"}, {"art": &"beschwoerung"},
		{"art": &"aufladung"}, {"art": &"entfesselt"}, {"art": &"bannwelle"},
		{"art": &"phase", "phase": 2}, {"art": "phase", "phase": 3},
		{"art": &"status", "status": Enums.Status.PROTECT},
		{"art": &"status", "status": Enums.Status.ATK_UP},
		{"art": &"status", "status": Enums.Status.WEAKEN},
		{"art": &"element", "element": Enums.Element.HOLY, "heilt": true},
		{"art": &"widerstand", "status": Enums.Status.STUN}, {"art": &"ausweichen"},
	]
	for element in Enums.Element.values():
		ereignisse.append({"art": &"element", "element": element})
	var alle_da := true
	for e in ereignisse:
		var klang: StringName = sfx_skript.klang_fuer(e)
		if klang == &"" or not sounds.has(klang):
			alle_da = false
			printerr("    kein Klang für %s (%s)" % [e, klang])
	_check(alle_da, "jedes Kampf-Ereignis (%d Arten) hat einen existierenden Klang" % ereignisse.size())
	_check(sfx_skript.klang_fuer({"art": &"status", "status": Enums.Status.ATK_UP}) == &"buff"
		and sfx_skript.klang_fuer({"art": &"status", "status": Enums.Status.WEAKEN}) == &"debuff",
		"Stärkung klingt als Buff, Schwächung als Debuff")
	_check(sfx_skript.klang_fuer({"art": &"element", "element": Enums.Element.FIRE}) == &"feuer"
		and sfx_skript.klang_fuer({"art": &"element", "element": Enums.Element.ICE}) == &"eis",
		"jedes Element hat seinen eigenen Klang")
	_check(sfx_skript.klang_fuer({"art": &"unbekannt"}) == &"", "unbekannte Ereignisse bleiben still")
	# Abgewehrte Kontrolle und Ausweichen: vorher stumm (nur eine Logzeile).
	# Beim Koop-Gast kommt die Art als Text an.
	_check(sfx_skript.klang_fuer({"art": &"widerstand"}) == &"widerstand"
		and sfx_skript.klang_fuer({"art": "ausweichen"}) == &"ausweichen",
		"Widerstand und Ausweichen haben eigene Klänge (auch mit der Art als Text aus dem Netz)")
	_check(sounds.has(&"ausweichen") and (sounds[&"ausweichen"] as AudioStreamWAV).get_length() < 0.3
		and sounds.has(&"widerstand") and (sounds[&"widerstand"] as AudioStreamWAV).get_length() < 0.4,
		"beide Klänge sind kurz (sie begleiten nur die Schrift an der Figur)")
	_check(sfx_skript.klang_fuer({"art": &"waffe", "verfehlt": true}) == &""
		and sfx_skript.klang_fuer({"art": &"waffe"}) == &"treffer",
		"ein Hieb, dem das Ziel ausweicht, klingt nicht nach Treffer")
	_check(sfx_skript.klang_fuer({"art": &"zustand", "status": Enums.Status.STUN}) == &"",
		"der Zustand aus einer Element-Signatur bleibt still (das Element klingt schon)")


func _test_musik() -> void:
	print("Musik (Partituren und Rendern):")
	var musik: Node = load("res://autoload/music.gd").new()
	var vollstaendig := true
	for name in musik.RENDER_REIHENFOLGE:
		if name != &"sieg" and name != &"niederlage" and not musik.PARTITUREN.has(name):
			vollstaendig = false
	_check(vollstaendig, "jeder Track in der Render-Reihenfolge hat eine Partitur")
	for biom in Enums.Biome.values():
		var track: StringName = musik.biom_track(biom)
		_check(musik.PARTITUREN.has(track), "Biom %d hat einen eigenen Track (%s)" % [biom, track])
	# Kampf-Varianten je Biom: eigene Partitur, gleiches Format, anderer Modus/Seed.
	var kampf_seeds := {}
	for biom in Enums.Biome.values():
		var kampf: StringName = musik.kampf_track(biom)
		var p: Dictionary = musik.PARTITUREN.get(kampf, {})
		_check(not p.is_empty() and kampf in musik.RENDER_REIHENFOLGE and int(p.get("bpm", 0)) >= 120,
			"Biom %d hat einen Kampf-Track (%s, %d BPM)" % [biom, kampf, int(p.get("bpm", 0))])
		kampf_seeds["%s/%s" % [p.get("modus", ""), p.get("seed", 0)]] = true
	_check(kampf_seeds.size() == Enums.Biome.size(), "die Kampf-Tracks der Biome unterscheiden sich (%d)" % kampf_seeds.size())
	_check(musik.ebenen_track(Enums.Biome.CAVE, false, false) == &"hoehle"
		and musik.ebenen_track(Enums.Biome.CAVE, true, false) == &"boss_ebene"
		and musik.ebenen_track(Enums.Biome.CAVE, true, true) == &"sieg",
		"Ebene: Biom-Track · Boss-Ebene eigene Stimmung · nach dem Bosssieg der Sieg-Track")
	var ersatz_ok := true
	for name in musik.ERSATZ:
		var ersatz: StringName = musik.ERSATZ[name]
		if musik.RENDER_REIHENFOLGE.find(ersatz) < 0 \
				or musik.RENDER_REIHENFOLGE.find(ersatz) > musik.RENDER_REIHENFOLGE.find(name):
			ersatz_ok = false
	_check(ersatz_ok, "jeder Ersatz-Track ist vor seiner Variante fertig gerendert")
	var gang: AudioStreamWAV = musik.render_partitur(musik.PARTITUREN[&"boss_ebene"])
	_check(gang.stereo and gang.loop_mode == AudioStreamWAV.LOOP_FORWARD and gang.get_length() >= 30.0,
		"Boss-Ebene: Stereo-Loop (%.0f s)" % gang.get_length())
	var stadt: AudioStreamWAV = musik.render_partitur(musik.PARTITUREN[&"stadt"])
	_check(stadt.stereo and stadt.loop_mode == AudioStreamWAV.LOOP_FORWARD,
		"Track ist ein Stereo-Loop")
	_check(stadt.get_length() >= 40.0, "Stadt-Track ist lang genug (%.0f s ≥ 40 s)" % stadt.get_length())
	var stille := true
	for i in range(0, stadt.data.size() - 1, 4001 * 2):
		if absi(stadt.data.decode_s16(i)) > 200:
			stille = false
			break
	_check(not stille, "Track enthält hörbare Samples")
	var sieg: AudioStreamWAV = musik.render_sieg()
	_check(sieg.loop_begin > 0 and sieg.loop_begin < sieg.loop_end,
		"Sieg: Fanfare einmal, danach Schleife (loop_begin %d)" % sieg.loop_begin)
	musik.free()
