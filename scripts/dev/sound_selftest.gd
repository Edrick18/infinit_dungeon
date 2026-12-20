extends SceneTree
## Headless-Selbsttest für Klang: prozedurale Effekte, Musik (Partituren,
## Fortsetzen), Atmo-Schleifen und -Einzelklänge, Schritte sowie der Abgleich aller im
## Spielcode gespielten Klangnamen mit dem Katalog.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/sound_selftest.gd
##
## Läuft nach dem ersten Bild: erst dann hängen eigene Knoten im Baum (_ready)
## und spielen wirklich ab. Sfx, Music und Atmo werden trotzdem als eigene
## Instanzen geprüft, nicht als die Autoloads des Laufs.

## Aufrufe, deren Klammer Klangnamen trägt (im ganzen Spielcode). Die
## Kampf-Banner bekommen ihren Klang als Argument (KampfUi.banner).
const AUFRUFE: Array[String] = ["Sfx.play(", "Sfx.play.bind(", "_klang_spaeter(", "KampfUi.banner("]
## Dasselbe für einzelne Dateien: sfx.gd und kampf_ui.gd rufen sich selbst
## ohne Vorsilbe auf, die Lautstärke-Regler der Optionen reichen ihren
## Probe-Klang durch.
const AUFRUFE_JE_DATEI := {
	"res://autoload/sfx.gd": ["play(", "play.bind("],
	"res://scripts/ui/kampf_ui.gd": ["banner("],
	"res://scripts/ui/options_scene.gd": ["_regler("],
}
## Sfx.play(variable): nur diese Durchreicher sind bekannt — ihre Quelle
## liest der Abgleich an anderer Stelle (Rückgaben von Sfx.klang_fuer,
## KampfUi.banner(…), _regler(…), _klang_spaeter(…)). Ein neuer Aufruf mit
## Variable muss hier eingetragen und seine Quelle oben erfasst werden,
## sonst sähe der Abgleich seine Namen nicht.
const DURCHREICHER := {
	"res://scripts/stil3d/kampf_effekte.gd": ["klang"],
	"res://scripts/ui/kampf_ui.gd": ["klang"],
	"res://scripts/ui/options_scene.gd": ["probe"],
	"res://scripts/ui/battle_scene.gd": ["name"],
}
## Katalognamen, die bewusst nirgends gespielt werden (mit Begründung).
const UNGESPIELT_ERLAUBT := {}

var failures := 0
var _musik_rms_db := 0.0  ## Effektivwert des Stadt-Stücks (Vergleich für die Atmo)


func _initialize() -> void:
	await process_frame
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_generation()
	_test_verdrahtung()
	_test_playback()
	_test_kampf_klaenge()
	_test_musik()
	_test_fortsetzen()
	_test_ducken()
	_test_spielweise()
	_test_atmo_schleifen()
	_test_atmo_blenden()
	_test_atmo_ereignisse()
	_test_schritte_und_orte()
	_test_effekt_lautheit()
	await _test_effekt_verhalten()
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

	var all_valid := true
	for name in sounds:
		var stream: AudioStreamWAV = sounds[name]
		if stream == null or stream.data.size() < 100 or stream.get_length() <= 0.0:
			all_valid = false
			printerr("    kaputt: %s" % name)
	_check(all_valid, "jeder Klang hat echte Samples und eine Länge > 0")

	var fanfare: AudioStreamWAV = sounds[&"level_up"]
	var click: AudioStreamWAV = sounds[&"ui_klick"]
	_check(fanfare.get_length() > click.get_length(),
		"Fanfare ist länger als ein UI-Klick (%.2fs > %.2fs)"
		% [fanfare.get_length(), click.get_length()])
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


# --- Abgleich Quelltext » Katalog -----------------------------------------------

## Sfx.play ignoriert unbekannte Namen still: ein Tippfehler fiele im Spiel
## nie auf. Deshalb liest dieser Test den Quelltext: (a) jeder gespielte Name
## steht im Katalog, (b) jeder Katalogname wird irgendwo gespielt.
func _test_verdrahtung() -> void:
	print("Klangnamen im Spielcode » Katalog:")
	var sfx: Node = load("res://autoload/sfx.gd").new()
	var katalog: Dictionary = sfx.generate_all()
	sfx.free()
	var dateien: Array[String] = []
	_skripte_sammeln("res://autoload", dateien)
	_skripte_sammeln("res://scripts", dateien)
	_check(dateien.size() > 50, "Spielcode gefunden (%d Skripte, ohne scripts/dev)" % dateien.size())
	var gespielt := {}       # Name » erste Fundstelle
	var unbekannt: Array[String] = []
	for datei in dateien:
		var text := _ohne_kommentare(FileAccess.get_file_as_string(datei))
		var muster: Array = AUFRUFE.duplicate()
		muster.append_array(AUFRUFE_JE_DATEI.get(datei, []))
		for aufruf: String in muster:
			for klammer in _klammern(text, aufruf):
				for name in _namen_in(klammer):
					if not gespielt.has(name):
						gespielt[name] = datei
				# Sfx.play(variable): die Quelle der Variable muss bekannt sein.
				if aufruf.begins_with("Sfx.play") and _namen_in(_erstes_argument(klammer)).is_empty():
					var variable := _erstes_argument(klammer).strip_edges()
					if variable not in DURCHREICHER.get(datei, []):
						unbekannt.append("%s: Sfx.play(%s)" % [datei, variable])
	# Rückgaben von Sfx.klang_fuer und die Element-Tabelle (gespielt über
	# KampfEffekte: Sfx.play(Sfx.klang_fuer(e))).
	var sfx_text := _ohne_kommentare(FileAccess.get_file_as_string("res://autoload/sfx.gd"))
	var zuordnung := _abschnitt(sfx_text, "static func klang_fuer", "\nfunc ")
	_check(not zuordnung.is_empty(), "Sfx.klang_fuer im Quelltext gefunden")
	for zeile in zuordnung.split("\n"):
		if zeile.contains("return"):
			for name in _namen_in(zeile):
				if not gespielt.has(name):
					gespielt[name] = "Sfx.klang_fuer"
	for name in _namen_in(_abschnitt(sfx_text, "const ELEMENT_KLAENGE", "}")):
		if not gespielt.has(name):
			gespielt[name] = "Sfx.ELEMENT_KLAENGE"

	for stelle in unbekannt:
		printerr("    Klang aus unbekannter Quelle: %s" % stelle)
	_check(unbekannt.is_empty(), "jeder Aufruf Sfx.play(variable) hat eine bekannte Quelle (DURCHREICHER)")
	_check(gespielt.size() >= 40, "gespielte Klangnamen gefunden (%d)" % gespielt.size())
	var fehlt: Array[String] = []
	for name in gespielt:
		if not katalog.has(StringName(name)):
			fehlt.append("%s (%s)" % [name, gespielt[name]])
	for eintrag in fehlt:
		printerr("    gespielt, aber nicht im Katalog: %s" % eintrag)
	_check(fehlt.is_empty(), "(a) jeder im Spielcode gespielte Klangname existiert im Katalog")
	var stumm: Array[String] = []
	for name in katalog:
		if not gespielt.has(String(name)) and not UNGESPIELT_ERLAUBT.has(name):
			stumm.append(String(name))
	for name in stumm:
		printerr("    im Katalog, aber nie gespielt: %s" % name)
	_check(stumm.is_empty(), "(b) jeder Katalogname (%d) wird irgendwo gespielt (%d Ausnahmen)"
		% [katalog.size(), UNGESPIELT_ERLAUBT.size()])
	var veraltet := false
	for name in UNGESPIELT_ERLAUBT:
		if gespielt.has(String(name)) or not katalog.has(name):
			veraltet = true
	_check(not veraltet, "die Ausnahmeliste nennt nur Katalognamen, die wirklich ungespielt sind")
	# Der Abgleich selbst: erkennt Namen in bedingten Ausdrücken und über
	# Zeilen hinweg, übergeht Kommentare.
	var probe := "\tSfx.play(&\"a\" if x(1) == &\"z\"\n\t\telse &\"b\", -3.0)\n\t# Sfx.play(&\"c\")\n\tSfx.play(klang)\n"
	var gefunden: Array[String] = []
	for klammer in _klammern(_ohne_kommentare(probe), "Sfx.play("):
		gefunden.append_array(_namen_in(klammer))
	_check(gefunden == (["a", "b"] as Array[String]),
		"der Abgleich liest Namen aus mehrzeiligen Aufrufen, nicht aus Vergleichen und Kommentaren")


## Alle .gd unter `ordner` (rekursiv), ohne die Dev-Werkzeuge.
func _skripte_sammeln(ordner: String, ziel: Array[String]) -> void:
	for name in DirAccess.get_files_at(ordner):
		if name.ends_with(".gd"):
			ziel.append(ordner.path_join(name))
	for unter in DirAccess.get_directories_at(ordner):
		if ordner.path_join(unter) != "res://scripts/dev":
			_skripte_sammeln(ordner.path_join(unter), ziel)


func _ohne_kommentare(text: String) -> String:
	var zeilen: PackedStringArray = []
	for zeile in text.replace("\r", "").split("\n"):
		if not zeile.strip_edges().begins_with("#"):
			zeilen.append(zeile)
	return "\n".join(zeilen)


## Inhalt der Klammer jedes Vorkommens von `aufruf` (bis zur passenden
## schließenden Klammer, auch über Zeilen). Der Aufruf muss an einer
## Wortgrenze beginnen: "play(" trifft weder "_abspielen(" noch "x.play(".
func _klammern(text: String, aufruf: String) -> Array[String]:
	var out: Array[String] = []
	var ab := 0
	while true:
		var start := text.find(aufruf, ab)
		if start < 0:
			break
		ab = start + aufruf.length()
		if start > 0:
			var davor := text.unicode_at(start - 1)
			var wortzeichen := (davor >= 48 and davor <= 57) or (davor >= 65 and davor <= 90) \
				or (davor >= 97 and davor <= 122) or davor == 95 or davor == 46
			if wortzeichen:
				continue
		var tiefe := 1
		var i := ab
		var in_text := false
		while i < text.length() and tiefe > 0:
			var z := text[i]
			if z == "\"":
				in_text = not in_text
			elif not in_text:
				if z == "(":
					tiefe += 1
				elif z == ")":
					tiefe -= 1
			i += 1
		out.append(text.substr(ab, i - ab - 1))
	return out


## Erstes Argument einer Klammer (bis zum ersten Komma auf oberster Ebene).
func _erstes_argument(klammer: String) -> String:
	var tiefe := 0
	var in_text := false
	for i in klammer.length():
		var z := klammer[i]
		if z == "\"":
			in_text = not in_text
		elif not in_text:
			if z == "(" or z == "[" or z == "{":
				tiefe += 1
			elif z == ")" or z == "]" or z == "}":
				tiefe -= 1
			elif z == "," and tiefe == 0:
				return klammer.substr(0, i)
	return klammer


## Alle &"name"-Literale eines Textstücks (leere zählen nicht). Literale
## hinter einem Vergleich sind Bedingungen, keine Klänge
## (… if e.get("art") == &"waffe" else …).
func _namen_in(text: String) -> Array[String]:
	var vergleich := RegEx.new()
	vergleich.compile("[=!]=\\s*&\"[A-Za-z0-9_]*\"")
	var regex := RegEx.new()
	regex.compile("&\"([A-Za-z0-9_]+)\"")
	var out: Array[String] = []
	for treffer in regex.search_all(vergleich.sub(text, "", true)):
		out.append(treffer.get_string(1))
	return out


func _abschnitt(text: String, von: String, bis: String) -> String:
	var start := text.find(von)
	if start < 0:
		return ""
	var ende := text.find(bis, start + von.length())
	return text.substr(start, (ende - start) if ende >= 0 else -1)


# --- Pegel -----------------------------------------------------------------------

## [Effektivwert, Spitze] eines 16-Bit-Streams in Abtastwert-Einheiten (jeder
## `schritt`-te Wert; bei Stereo beide Kanäle).
func _pegel(stream: AudioStreamWAV, schritt := 1) -> Array:
	var daten := stream.data
	var summe := 0.0
	var spitze := 0
	var anzahl := 0
	for i in range(0, daten.size() - 1, 2 * schritt):
		var v := daten.decode_s16(i)
		summe += float(v) * v
		spitze = maxi(spitze, absi(v))
		anzahl += 1
	return [sqrt(summe / maxi(1, anzahl)), spitze]


## Abtastwert-Einheiten » dB unter Vollaussteuerung.
func _db(wert: float) -> float:
	return linear_to_db(maxf(wert, 0.5) / 32768.0)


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


## Lautestes 50-ms-Fenster in dBFS (wie klang_export.gd).
func _laut_db(stream: AudioStreamWAV) -> float:
	var daten := stream.data
	var fenster := int(stream.mix_rate * 0.05)
	var anzahl := daten.size() / 2
	var lautest := 0.0
	var summe := 0.0
	for i in anzahl:
		var w := daten.decode_s16(i * 2) / 32768.0
		summe += w * w
		if (i + 1) % fenster == 0 or i == anzahl - 1:
			lautest = maxf(lautest, sqrt(summe / fenster))
			summe = 0.0
	return linear_to_db(maxf(lautest, 0.00001))


func _test_effekt_lautheit() -> void:
	print("Effekte: Lautheit je Gruppe und Varianten:")
	var sfx: Node = load("res://autoload/sfx.gd").new()
	var gruppen := {}  # Gruppe » [leisester, lautester]
	var spitze := -100.0
	var knackt: Array[String] = []
	var gleich: Array[String] = []
	var bytes := 0
	for name: StringName in sfx.KATALOG:
		var gruppe: StringName = sfx.KATALOG[name][1]
		var abdruecke := {}
		for stream: AudioStreamWAV in sfx.varianten(name):
			var laut := _laut_db(stream)
			var grenzen: Array = gruppen.get(gruppe, [laut, laut])
			gruppen[gruppe] = [minf(grenzen[0], laut), maxf(grenzen[1], laut)]
			spitze = maxf(spitze, _db(_pegel(stream)[1]))
			# Ende ausgeblendet (kein Knacken), 16 Bit.
			if absi(stream.data.decode_s16(stream.data.size() - 2)) > 40 \
					or stream.format != AudioStreamWAV.FORMAT_16_BITS:
				knackt.append(String(name))
			abdruecke[hash(stream.data)] = true
			bytes += stream.data.size()
		if abdruecke.size() != int(sfx.KATALOG[name][3]):
			gleich.append(String(name))
	for gruppe: StringName in [&"leise", &"oberflaeche", &"welt", &"kampf", &"wucht"]:
		var grenzen: Array = gruppen.get(gruppe, [0.0, 99.0])
		print("  %s: %.1f bis %.1f dBFS" % [gruppe, grenzen[0], grenzen[1]])
		_check(grenzen[1] - grenzen[0] <= 3.2,
			"Gruppe %s: höchstens rund 3 dB Unterschied (%.1f dB)" % [gruppe, grenzen[1] - grenzen[0]])
	_check(gruppen[&"leise"][1] <= gruppen[&"oberflaeche"][0] - 6.0
		and gruppen[&"oberflaeche"][1] < gruppen[&"kampf"][0]
		and gruppen[&"kampf"][1] < gruppen[&"wucht"][0]
		and gruppen[&"welt"][0] > gruppen[&"oberflaeche"][1]
		and gruppen[&"welt"][1] < gruppen[&"wucht"][0],
		"Ordnung: Schritte/Fokus weit unter der Oberfläche, darüber Welt/Kampf, am stärksten die Höhepunkte")
	for name: StringName in [&"level_up", &"seltener_fund", &"boss_auftritt", &"boss_tod", &"boss_phase"]:
		_check(sfx.KATALOG[name][1] == &"wucht", "%s gehört zu den Höhepunkten" % name)
	_check(spitze <= -0.9, "nichts übersteuert (höchste Spitze %.1f dBFS)" % spitze)
	_check(knackt.is_empty(), "jeder Klang endet ausgeblendet %s" % [knackt])
	_check(gleich.is_empty(), "die Varianten eines Klangs unterscheiden sich %s" % [gleich])
	for name: StringName in [&"ui_klick", &"treffer", &"schritt", &"schritt_weich", &"gold", &"block", &"krit", &"dot"]:
		_check(int(sfx.KATALOG[name][3]) >= 3, "häufiger Klang %s hat mehrere Varianten" % name)
	print("  Alle Klänge samt Varianten: %.1f MB" % (bytes / 1048576.0))
	sfx.free()


## Doppelklang, Fokus, Esc, Absenken der Musik und der Hintergrund-Thread.
func _test_effekt_verhalten() -> void:
	print("Effekte: Verhalten (Klick, Fokus, Esc, Musik absenken):")
	var sfx: Node = load("res://autoload/sfx.gd").new()
	root.add_child(sfx)
	var musik_skript := GDScript.new()
	musik_skript.source_code = "extends Node\nvar aufrufe: Array = []\nfunc ducken(db: float = -6.0, dauer: float = 0.6) -> void:\n\taufrufe.append([db, dauer])\n"
	musik_skript.reload()
	var musik: Node = musik_skript.new()
	sfx.musik_knoten = musik

	# Ein Knopf, dessen Handler selbst klingt: kein zusätzlicher Klick — egal,
	# ob der Handler vor oder nach dem Klick-Klang verbunden wurde.
	for vorher: bool in [true, false]:
		var knopf := Button.new()
		var antwort := func() -> void: sfx.play(&"gold")
		if vorher:
			knopf.pressed.connect(antwort)
		root.add_child(knopf)
		if not vorher:
			knopf.pressed.connect(antwort)
		sfx._zuletzt.clear()
		knopf.pressed.emit()
		await process_frame
		await process_frame
		_check(sfx._zuletzt.has(&"gold") and not sfx._zuletzt.has(&"ui_klick"),
			"Knopf mit eigenem Klang klickt nicht zusätzlich (Handler %s)" % ("zuerst" if vorher else "danach"))
		knopf.free()
	var schlicht := Button.new()
	root.add_child(schlicht)
	sfx._zuletzt.clear()
	schlicht.pressed.emit()
	await process_frame
	await process_frame
	_check(sfx._zuletzt.has(&"ui_klick"), "ein Knopf ohne eigenen Klang klickt")
	sfx._zuletzt.clear()
	schlicht.pressed.emit()
	sfx.play(&"zug")
	await process_frame
	await process_frame
	_check(sfx._zuletzt.has(&"ui_klick") and sfx._zuletzt.has(&"zug"), "der Zugbeginn ersetzt den Klick nicht")
	sfx._zuletzt.clear()
	schlicht.pressed.emit()
	sfx.play(&"zurueck")
	await process_frame
	await process_frame
	_check(sfx._zuletzt.has(&"zurueck") and not sfx._zuletzt.has(&"ui_klick"), "Esc-Klang ersetzt den Klick")

	# Fokus: nur bei Tasten-/Stick-Navigation.
	sfx._zuletzt.clear()
	var zweiter := Button.new()
	root.add_child(zweiter)
	schlicht.grab_focus()
	_check(not sfx._zuletzt.has(&"fokus"), "Fokus ohne Navigation (Fenster öffnet, Maus) bleibt still")
	var runter := InputEventAction.new()
	runter.action = &"ui_down"
	runter.pressed = true
	sfx._input(runter)
	zweiter.grab_focus()
	_check(sfx._zuletzt.has(&"fokus"), "Fokuswechsel per Tastatur klingt")

	# Fenster schließen: nur durch Esc.
	await process_frame
	sfx._zuletzt.clear()
	sfx.fenster_zu()
	await process_frame
	_check(not sfx._zuletzt.has(&"zurueck"), "Schließen ohne Esc bleibt still")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	var echt: Node = root.get_node(^"Sfx")
	echt._zuletzt.erase(&"zurueck")
	echt._input(esc)
	var ebene := CanvasLayer.new()
	root.add_child(ebene)
	load("res://scripts/ui/bewegung.gd").zu(ebene)
	await process_frame
	await process_frame
	_check(echt._zuletzt.has(&"zurueck"), "Esc schließt ein Fenster mit Klang (Bewegung.zu)")

	# Musik absenken: nur für wichtige Effekte.
	sfx._zuletzt.clear()
	musik.aufrufe.clear()
	sfx.play(&"treffer")
	_check(musik.aufrufe.is_empty(), "ein gewöhnlicher Treffer lässt die Musik in Ruhe")
	sfx.play(&"level_up")
	_check(musik.aufrufe.size() == 1 and musik.aufrufe[0][0] < 0.0 and musik.aufrufe[0][1] > 0.5,
		"Level-Aufstieg senkt die Musik kurz ab %s" % [musik.aufrufe])

	# Hintergrund-Thread: baut alles, was noch niemand gebraucht hat.
	var soll := 0
	for name: StringName in sfx.KATALOG:
		soll += int(sfx.KATALOG[name][3])
	var beginn := Time.get_ticks_msec()
	while sfx._thread.is_alive() and Time.get_ticks_msec() - beginn < 60000:
		await process_frame
	_check(not sfx._thread.is_alive() and sfx._vorrat.size() == soll,
		"der Thread erzeugt alle %d Klänge (%d im Vorrat)" % [soll, sfx._vorrat.size()])
	schlicht.free()
	zweiter.free()
	musik.free()
	root.remove_child(sfx)
	sfx.free()

	for datei: String in ["res://scripts/ui/battle_scene.gd", "res://scripts/ui/coop_battle_scene.gd"]:
		var text := FileAccess.get_file_as_string(datei)
		_check(text.contains("Sfx.play(&\"zug\")") and text.contains("Sfx.play(&\"erfahrung\")")
			and text.contains("Sfx.play.bind(&\"gold\")"),
			"%s: Zugbeginn, Erfahrung und Gold klingen" % datei.get_file())
	_check(_abschnitt(FileAccess.get_file_as_string("res://scripts/ui/bildschirm.gd"), "class EscWaechter",
		"\nfunc ").contains("Sfx.play(&\"zurueck\")"), "Esc = Zurück klingt in jeder Szene")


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
		{"art": &"status", "status": Enums.Status.GUARD},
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
	# Verteidigen ist eine Schutzhaltung: eigener, kurzer Schutz-Klang statt
	# des Debuff-Klangs (auch mit der Art als Text aus dem Netz).
	_check(sfx_skript.klang_fuer({"art": &"status", "status": Enums.Status.GUARD}) == &"verteidigen"
		and sfx_skript.klang_fuer({"art": "status", "status": Enums.Status.GUARD}) == &"verteidigen",
		"Verteidigen (GUARD) klingt als Schutz, nicht als Schwächung")
	if sounds.has(&"verteidigen") and sounds.has(&"schutzwall") and sounds.has(&"hinterhalt"):
		var verteidigen: AudioStreamWAV = sounds[&"verteidigen"]
		var schutzwall: AudioStreamWAV = sounds[&"schutzwall"]
		_check(verteidigen.get_length() < schutzwall.get_length()
			and _pegel(verteidigen)[1] < _pegel(schutzwall)[1],
			"Verteidigen ist kürzer und leiser als der Schutzwall (%.2fs < %.2fs)"
			% [verteidigen.get_length(), schutzwall.get_length()])
		var hinterhalt: AudioStreamWAV = sounds[&"hinterhalt"]
		_check(hinterhalt.get_length() < 0.4, "Hinterhalt ist ein kurzer Schlag (%.2fs)" % hinterhalt.get_length())
	else:
		_check(false, "Klänge verteidigen, schutzwall und hinterhalt existieren")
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
	var stadt_pegel := _pegel(stadt, 7)
	_musik_rms_db = _db(stadt_pegel[0])
	print("  Pegel Stadt-Stück: Effektivwert %.1f dB, Spitze %.1f dB · Boss-Ebene: Effektivwert %.1f dB"
		% [_musik_rms_db, _db(stadt_pegel[1]), _db(_pegel(gang, 7)[0])])
	var sieg: AudioStreamWAV = musik.render_sieg()
	_check(sieg.loop_begin > 0 and sieg.loop_begin < sieg.loop_end,
		"Sieg: Fanfare einmal, danach Schleife (loop_begin %d)" % sieg.loop_begin)
	# Partituren in sich stimmig: je Teil so viele Takte wie Akkorde, jeder Takt
	# 16 Sechzehntel, alle Instrumente, Figuren und Muster bekannt.
	var alle: Array = musik.PARTITUREN.values()
	alle.append(musik.SIEG)
	alle.append(musik.NIEDERLAGE)
	var fehler: Array[String] = []
	for p: Dictionary in alle:
		_partitur_pruefen(musik, p, fehler)
	_check(fehler.is_empty(), "alle %d Partituren sind vollständig (Takte, Akkorde, Instrumente) %s"
		% [alle.size(), fehler])
	# Mastern: Lautheit wie verlangt, kein Übersteuern, echtes Stereo, Naht.
	var kampf_stueck: AudioStreamWAV = musik.render_partitur(musik.PARTITUREN[&"kampf"])
	var lautheit := {}
	for eintrag: Array in [["Stadt", stadt, musik.PARTITUREN[&"stadt"]],
			["Kampf", kampf_stueck, musik.PARTITUREN[&"kampf"]],
			["Boss-Ebene", gang, musik.PARTITUREN[&"boss_ebene"]], ["Sieg", sieg, musik.SIEG],
			["Niederlage", musik.render_niederlage(), musik.NIEDERLAGE]]:
		var stueck: AudioStreamWAV = eintrag[1]
		var ziel := float(eintrag[2]["lufs"])
		var lufs := _lufs(stueck)
		lautheit[eintrag[0]] = lufs
		var spitze_db := _db(_pegel(stueck)[1])
		var seite := _stereobreite(stueck)
		var naht := _naht_stereo(stueck)
		_check(absf(lufs - ziel) <= 1.5, "%s: Lautheit %.1f LUFS (Ziel %.1f)" % [eintrag[0], lufs, ziel])
		_check(spitze_db <= -1.0, "%s: kein Übersteuern (Spitze %.1f dBFS)" % [eintrag[0], spitze_db])
		_check(seite > -15.0, "%s: breites Stereobild (Seiten %.1f dB unter der Mitte)" % [eintrag[0], -seite])
		_check(naht <= 1.0, "%s: die Schleife schließt ohne Sprung (%.2f)" % [eintrag[0], naht])
	_check(lautheit["Kampf"] >= lautheit["Stadt"] + 0.8,
		"Kampfmusik lauter als die Stadt (%.1f gegen %.1f LUFS)" % [lautheit["Kampf"], lautheit["Stadt"]])
	# Fortsetzen: jedes Erkundungsstück (Biome, Stadt, Boss-Ebene, Menü) steht
	# in FORTSETZEN, kein Kampf-, Boss-, Sieg- oder Niederlage-Stück.
	var erkundung: Array[StringName] = [&"menu", &"stadt", &"boss_ebene"]
	for biom in Enums.Biome.values():
		erkundung.append(musik.biom_track(biom))
	var liste_ok: bool = musik.FORTSETZEN.size() == erkundung.size()
	for name in erkundung:
		if name not in musik.FORTSETZEN:
			liste_ok = false
	for biom in Enums.Biome.values():
		if musik.kampf_track(biom) in musik.FORTSETZEN:
			liste_ok = false
	_check(liste_ok and &"boss" not in musik.FORTSETZEN and &"sieg" not in musik.FORTSETZEN
		and &"niederlage" not in musik.FORTSETZEN,
		"fortgesetzt werden genau die Erkundungsstücke (%d)" % musik.FORTSETZEN.size())
	# Startstelle: gemerkte Stelle nur für Erkundungsstücke, auf die Länge begrenzt.
	musik._tracks = {&"stadt": stadt, &"kampf": stadt, &"sieg": sieg, &"boss_ebene": gang}
	musik._positionen = {&"stadt": 12.5, &"kampf": 12.5, &"sieg": 5.0,
		&"boss_ebene": gang.get_length() + 3.0, &"wald": 7.0}
	_check(is_equal_approx(musik.start_position(&"stadt"), 12.5),
		"Erkundungsstück beginnt an der gemerkten Stelle (%.1f s)" % musik.start_position(&"stadt"))
	_check(musik.start_position(&"kampf") == 0.0, "Kampfstück beginnt trotz gemerkter Stelle von vorn")
	_check(musik.start_position(&"sieg") == 0.0, "Stück mit Vorspann (Sieg-Fanfare) beginnt von vorn")
	_check(absf(musik.start_position(&"boss_ebene") - 3.0) < 0.01,
		"Stelle hinter dem Ende wird auf die Länge begrenzt (%.2f s)" % musik.start_position(&"boss_ebene"))
	_check(musik.start_position(&"wald") == 0.0 and musik.start_position(&"hoehle") == 0.0,
		"noch nicht gerendertes oder nie gehörtes Stück beginnt bei 0")
	musik.free()


func _partitur_pruefen(musik: Node, p: Dictionary, fehler: Array[String]) -> void:
	var form := String(p["form"])
	if p["satz"].size() != form.length():
		fehler.append("Satz passt nicht zur Form %s" % form)
		return
	for teil in form:
		var akkorde := String(p["akkorde"][teil]).split(" ", false)
		var takte: Array = musik.takte_lesen(p["melodie"][teil])
		if takte.size() != akkorde.size():
			fehler.append("%s: %d Takte, %d Akkorde" % [teil, takte.size(), akkorde.size()])
		for takt: Dictionary in takte:
			if takt["laenge"] != 16:
				fehler.append("%s: Takt mit %d Sechzehnteln" % [teil, takt["laenge"]])
		for akkord in akkorde:
			for halb in akkord.split("+"):
				if not musik.AKKORD_ARTEN.has(halb.right(1)):
					fehler.append("Akkord %s" % akkord)
	# Wiederholte Teile sind anders besetzt, sonst erkennt man die Schleife sofort.
	for i in form.length():
		for j in range(i + 1, form.length()):
			if form[i] == form[j] and p["satz"][i].hash() == p["satz"][j].hash():
				fehler.append("Teil %d und %d von %s gleich besetzt" % [i, j, form])
	for satz: Dictionary in p["satz"]:
		for stimme: String in satz.get("pause", {}):
			if stimme not in ["flaeche", "figur", "bass", "schlag", "gegen"]:
				fehler.append("Pause für %s" % stimme)
		for feld in ["lead", "gegen", "flaeche"]:
			for stimme: Array in musik.stimmen_lesen(satz.get(feld, "")):
				if not musik.KLAENGE.has(stimme[0]):
					fehler.append("Instrument %s" % stimme[0])
		for figur: Array in musik.stimmen_lesen(satz.get("figur", "")):
			if not musik.FIGUREN.has(figur[0]):
				fehler.append("Figur %s" % figur[0])
		if satz.has("bass") and not musik.BAESSE.has(satz["bass"]):
			fehler.append("Bass %s" % satz["bass"])
		if satz.has("pauke") and String(satz["pauke"]).length() != 16:
			fehler.append("Paukenmuster %s" % satz["pauke"])
		if satz.has("schlag"):
			var muster: Dictionary = musik.SCHLAEGE.get(satz["schlag"], {})
			if muster.is_empty():
				fehler.append("Schlagmuster %s" % satz["schlag"])
			var zeilen := muster.duplicate()
			zeilen.erase("fuellung")
			for gruppe: Dictionary in [zeilen, muster.get("fuellung", {})]:
				for name: String in gruppe:
					if not musik.TROMMELN.has(name) or String(gruppe[name]).length() != 16:
						fehler.append("%s in %s" % [name, satz["schlag"]])


## Lautheit in LUFS nach ITU-R BS.1770 (K-Bewertung, 0,4-s-Blöcke, Tore bei
## -70 und -10 LU); jeder zweite Frame eines Stereo-Streams reicht dafür.
func _lufs(stream: AudioStreamWAV) -> float:
	var daten := stream.data
	var rate := stream.mix_rate * 0.5
	var k := tan(PI * 1681.974450955533 / rate)
	var q := 0.7071752369554196
	var vh := pow(10.0, 3.999843853973347 / 20.0)
	var vb := pow(vh, 0.4996667741545416)
	var a0 := 1.0 + k / q + k * k
	var b0 := (vh + vb * k / q + k * k) / a0
	var b1 := 2.0 * (k * k - vh) / a0
	var b2 := (vh - vb * k / q + k * k) / a0
	var a1 := 2.0 * (k * k - 1.0) / a0
	var a2 := (1.0 - k / q + k * k) / a0
	k = tan(PI * 38.13547087602444 / rate)
	q = 0.5003270373238773
	a0 = 1.0 + k / q + k * k
	var c1 := 2.0 * (k * k - 1.0) / a0
	var c2 := (1.0 - k / q + k * k) / a0
	var teil := int(rate * 0.1)
	var n := daten.size() / 8
	var summen := PackedFloat64Array()
	summen.resize(n / teil + 1)
	for kanal in 2:
		var z1 := 0.0
		var z2 := 0.0
		var z3 := 0.0
		var z4 := 0.0
		for i in n:
			var x := daten.decode_s16(i * 8 + kanal * 2) / 32768.0
			var y := x * b0 + z1
			z1 = x * b1 - y * a1 + z2
			z2 = x * b2 - y * a2
			var o := y + z3
			z3 = y * -2.0 - o * c1 + z4
			z4 = y - o * c2
			summen[i / teil] += o * o
	var bloecke: Array[float] = []
	for i in summen.size() - 4:
		bloecke.append((summen[i] + summen[i + 1] + summen[i + 2] + summen[i + 3]) / (4.0 * teil))
	var tor := pow(10.0, (-70.0 + 0.691) / 10.0)
	var mittel := 0.0
	for runde in 2:
		var summe := 0.0
		var anzahl := 0
		for wert in bloecke:
			if wert > tor:
				summe += wert
				anzahl += 1
		mittel = summe / maxi(1, anzahl)
		tor = mittel * 0.1
	return -0.691 + 10.0 * log(maxf(mittel, 1e-12)) / log(10.0)


## Seitenanteil (L-R) gegen Mitte (L+R) in dB; Mono wäre sehr tief negativ.
func _stereobreite(stream: AudioStreamWAV) -> float:
	var daten := stream.data
	var mitte := 1.0
	var seite := 1.0
	for i in range(0, daten.size() / 4, 7):
		var l := daten.decode_s16(i * 4)
		var r := daten.decode_s16(i * 4 + 2)
		mitte += float(l + r) * (l + r)
		seite += float(l - r) * (l - r)
	return 10.0 * log(seite / mitte) / log(10.0)


## Sprung an der Naht (Ende » Loop-Anfang), geteilt durch den größten Schritt in
## den 50 ms davor und danach; höchstens 1 = fällt nicht auf (beide Kanäle).
func _naht_stereo(stream: AudioStreamWAV) -> float:
	var daten := stream.data
	var ende := stream.loop_end
	var anfang := stream.loop_begin
	var schlimmste := 0.0
	for kanal in 2:
		var wert := func(i: int) -> int: return daten.decode_s16(i * 4 + kanal * 2)
		var sprung := absi(wert.call(anfang) - wert.call(ende - 1))
		var umfeld := 1
		for i in range(1, int(0.05 * stream.mix_rate)):
			umfeld = maxi(umfeld, absi(wert.call(anfang + i) - wert.call(anfang + i - 1)))
			umfeld = maxi(umfeld, absi(wert.call(ende - i) - wert.call(ende - i - 1)))
		schlimmste = maxf(schlimmste, float(sprung) / umfeld)
	return schlimmste


## Ducken: kurz leiser, weich zurück — ohne Regler und Blenden anzufassen.
func _test_ducken() -> void:
	print("Musik ducken:")
	var musik: Node = load("res://autoload/music.gd").new()
	root.add_child(musik)
	musik._abbrechen = true
	var bus := AudioServer.get_bus_index(&"Musik")
	var verstaerker := 0
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i).resource_name == musik.DUCK_NAME:
			verstaerker += 1
	_check(verstaerker == 1, "genau ein Verstärker zum Ducken auf dem Musik-Bus (%d)" % verstaerker)
	var effekt: AudioEffectAmplify = musik._duck_effekt()
	var regler := AudioServer.get_bus_volume_db(bus)
	musik._tracks = {&"wald": _stille_schleife(20.0)}
	musik.play(&"wald", 0.05)
	var spieler: AudioStreamPlayer = musik._aktiver_player()
	var blende: Tween = musik._tween_von(spieler)
	musik.ducken(-6.0, 0.6)
	musik._duck_tween.custom_step(0.06)
	_check(absf(effekt.volume_db + 6.0) < 0.1, "ducken senkt die Musik ab (%.1f dB)" % effekt.volume_db)
	musik.ducken(-3.0, 0.2)
	musik._duck_tween.custom_step(0.06)
	_check(absf(effekt.volume_db + 6.0) < 0.1,
		"ein schwächeres Ducken hebt ein stärkeres nicht vorzeitig an (%.1f dB)" % effekt.volume_db)
	musik._duck_tween.custom_step(2.0)
	_check(absf(effekt.volume_db) < 0.01, "danach wieder volle Lautstärke (%.2f dB)" % effekt.volume_db)
	_check(AudioServer.get_bus_volume_db(bus) == regler and musik._tween_von(spieler) == blende
		and musik.current() == &"wald", "Lautstärkeregler, Blende und Stück bleiben unberührt")
	root.remove_child(musik)
	musik.free()


## Wie von Menschen gespielt: kein Ton und kein Schlag klingt zweimal
## hintereinander gleich, das Tempo gibt am Phrasenende nach.
func _test_spielweise() -> void:
	print("Musik: Spielweise (Fassungen, Tempo):")
	var musik: Node = load("res://autoload/music.gd").new()
	musik._nah.resize(44100)
	musik._fern.resize(44100)
	for i in 2:
		musik._note("violine", 69, i * 11025, 0.3, 1.0)
	_check(musik._cache.size() == 2, "derselbe Ton zweimal: zwei verschiedene Fassungen (%d)" % musik._cache.size())
	var werte: Array = musik._cache.values()
	_check(werte[0] != werte[1], "die Fassungen klingen verschieden")
	var vorige := -1
	var gleich := 0
	for i in 12:
		musik._trommel("snare", 0, 0, 0.9)
		var fassung: int = musik._zaehler["snare|0"]
		gleich += 1 if fassung == vorige else 0
		vorige = fassung
	_check(gleich == 0, "ein Schlag kommt nie zweimal hintereinander in derselben Fassung")
	musik._tempo_bauen([8], 0.2, 0.045)
	var takte: Array[int] = []
	for b in 8:
		takte.append(musik._t((b + 1) * 16) - musik._t(b * 16))
	var steigt := true
	for i in 8 * 16:
		steigt = steigt and musik._t(i + 1) > musik._t(i)
	var mittel := 16 * 0.2 * 22050.0
	_check(steigt and takte[7] > mittel * 1.015 and takte.min() > mittel * 0.97 and takte.max() < mittel * 1.06,
		"das Tempo atmet: letzter Takt der Phrase breiter (%.1f %%), sonst nah am Metronom"
		% ((takte[7] / mittel - 1.0) * 100.0))
	musik.free()


## Stille Schleife als Ersatz-Stück: der Ablauf braucht nur Länge und Player.
func _stille_schleife(sekunden: float) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var bytes := PackedByteArray()
	bytes.resize(int(sekunden * 22050) * 2)
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = int(sekunden * 22050)
	return wav


## Der ganze Ablauf mit echten Playern: Erkundung » Kampf » Erkundung.
func _test_fortsetzen() -> void:
	print("Musik fortsetzen (Erkundung » Kampf » Erkundung):")
	var musik: Node = load("res://autoload/music.gd").new()
	root.add_child(musik)
	musik._abbrechen = true  # der Render-Thread endet nach seinem ersten Stück
	musik._tracks = {&"wald": _stille_schleife(20.0), &"kampf": _stille_schleife(20.0),
		&"krypta": _stille_schleife(20.0)}
	musik.play(&"wald", 0.05)
	var erkundung: AudioStreamPlayer = musik._aktiver_player()
	_check(erkundung.playing and erkundung.get_playback_position() < 1.0,
		"das erste Mal beginnt das Stück am Anfang (%.2f s)" % erkundung.get_playback_position())
	erkundung.seek(7.0)  # so weit ist das Stück gelaufen, als der Kampf beginnt
	musik.play(&"kampf", 0.05)
	var gemerkt := float(musik._positionen.get(&"wald", -1.0))
	_check(gemerkt >= 7.0 and gemerkt < 8.0,
		"beim Wechsel in den Kampf merkt sich das Erkundungsstück seine Stelle (%.2f s)" % gemerkt)
	var kampf: AudioStreamPlayer = musik._aktiver_player()
	_check(kampf != erkundung and kampf.get_playback_position() < 1.0, "das Kampfstück beginnt am Anfang")
	kampf.seek(5.0)
	musik.play(&"wald", 0.05)
	var zurueck: AudioStreamPlayer = musik._aktiver_player()
	_check(zurueck.playing and zurueck.get_playback_position() >= 7.0 and zurueck.get_playback_position() < 8.5,
		"nach dem Kampf setzt das Erkundungsstück an der gemerkten Stelle fort (%.2f s)"
		% zurueck.get_playback_position())
	zurueck.seek(11.0)
	musik.play(&"kampf", 0.05)
	_check(musik._aktiver_player().get_playback_position() < 1.0,
		"der nächste Kampf beginnt wieder von vorn (%.2f s), nicht bei den gemerkten 5 s"
		% musik._aktiver_player().get_playback_position())
	# Ersatz-Stück (die Variante rendert noch): gemerkt wird unter dem Namen
	# des Stücks, das wirklich lief.
	musik.play(&"boss_ebene", 0.05)
	musik._aktiver_player().seek(4.0)
	musik.play(&"kampf", 0.05)
	_check(float(musik._positionen.get(&"krypta", -1.0)) >= 4.0 and not musik._positionen.has(&"boss_ebene"),
		"läuft ein Ersatz-Stück, zählt dessen Name (krypta %.2f s)" % float(musik._positionen.get(&"krypta", -1.0)))
	_check(float(musik._positionen.get(&"wald", -1.0)) >= 11.0, "die Stelle des Wald-Stücks bleibt daneben erhalten")
	root.remove_child(musik)
	musik.free()


# --- Atmo ------------------------------------------------------------------------

## Naht einer Schleife: [Sprung vom letzten zum ersten Abtastwert, größter
## Schritt in den 50 ms davor und danach]. Knackfrei = der Sprung fällt in
## seinem Umfeld nicht auf.
func _naht(stream: AudioStreamWAV) -> Array:
	var daten := stream.data
	var n := daten.size() / 2
	var fenster := mini(int(0.05 * stream.mix_rate), n / 2)
	var sprung := absi(daten.decode_s16(0) - daten.decode_s16((n - 1) * 2))
	var umfeld := 0
	for i in range(1, fenster):
		umfeld = maxi(umfeld, absi(daten.decode_s16(i * 2) - daten.decode_s16((i - 1) * 2)))
		umfeld = maxi(umfeld, absi(daten.decode_s16((n - i) * 2) - daten.decode_s16((n - i - 1) * 2)))
	return [sprung, umfeld]


## Anteil der Vorzeichenwechsel: grobes Maß für die Helligkeit eines Klangs.
func _helligkeit(stream: AudioStreamWAV) -> float:
	var daten := stream.data
	var wechsel := 0
	var vorher := daten.decode_s16(0)
	for i in range(2, daten.size() - 1, 2):
		var v := daten.decode_s16(i)
		if (v >= 0) != (vorher >= 0):
			wechsel += 1
		vorher = v
	return float(wechsel) / maxi(1, daten.size() / 2)


func _test_atmo_schleifen() -> void:
	print("Atmo-Schleifen (Pegel, Naht, Biome):")
	_check(root.get_node_or_null(^"Atmo") != null, "Atmo ist als Autoload eingetragen")
	var atmo: GDScript = load("res://autoload/atmo.gd")
	var schichten: Dictionary = atmo.SCHICHTEN
	var reihenfolge: Array = atmo.REIHENFOLGE
	_check(reihenfolge.size() == schichten.size(), "jede Schicht wird gerendert (%d)" % schichten.size())
	# Jedes Biom hat seine Schicht; die Biome klingen verschieden.
	var biom_schichten := {}
	for biom in Enums.Biome.values():
		var name: StringName = atmo.biom_schicht(biom)
		_check(schichten.has(name), "Biom %s hat eine Atmo (%s)" % [Enums.Biome.keys()[biom], name])
		biom_schichten[name] = true
	_check(biom_schichten.size() >= 3, "mindestens drei verschiedene Biom-Atmos (%d)" % biom_schichten.size())
	_check(schichten.has(&"lagerfeuer") and schichten.has(&"brunnen")
		and not biom_schichten.has(&"lagerfeuer") and not biom_schichten.has(&"brunnen"),
		"die Stadt hat eigene Schichten für Lagerfeuer und Brunnen")
	# Die Prüfung der Naht fängt eine offene Schleife wirklich (Rampe mit Sprung am Ende).
	var rampe := _stille_schleife(1.0)
	var rampen_daten := rampe.data
	for i in rampen_daten.size() / 2:
		rampen_daten.encode_s16(i * 2, -8000 + int(16000.0 * i / (rampen_daten.size() / 2)))
	rampe.data = rampen_daten
	var rampen_naht := _naht(rampe)
	_check(rampen_naht[0] > rampen_naht[1] * 100, "die Naht-Prüfung erkennt eine Schleife mit Sprung")
	# Vergleichsgröße: Spitze des Knopf-Klicks, wie er im Spiel erklingt.
	var sfx: Node = load("res://autoload/sfx.gd").new()
	var klick_db: float = _db(_pegel(sfx.generate_all()[&"ui_klick"])[1]) + sfx.MASTER_VOLUME_DB
	sfx.free()
	var helligkeiten := {}
	var abdruecke := {}
	var render_ms := 0
	for name: StringName in reihenfolge:
		var beginn := Time.get_ticks_msec()
		var stream: AudioStreamWAV = atmo.schleife(name)
		render_ms += Time.get_ticks_msec() - beginn
		var n := stream.data.size() / 2
		var pegel := _pegel(stream)
		var naht := _naht(stream)
		var laut_db: float = _db(pegel[0]) + float(schichten[name]["db"])
		var spitze_db: float = _db(pegel[1]) + float(schichten[name]["db"])
		helligkeiten[name] = _helligkeit(stream)
		abdruecke[hash(stream.data)] = true
		print("  %s: %.1f s · Datei: Effektivwert %.1f dB, Spitze %.1f dB · im Spiel bei voller Stärke: %.1f dB / Spitze %.1f dB · Naht %d bei Umfeld %d · Helligkeit %.3f"
			% [name, stream.get_length(), _db(pegel[0]), _db(pegel[1]), laut_db, spitze_db,
			naht[0], naht[1], helligkeiten[name]])
		_check(not stream.stereo and stream.loop_mode == AudioStreamWAV.LOOP_FORWARD
			and stream.loop_begin == 0 and stream.loop_end == n,
			"%s: Mono-Schleife über die ganze Länge" % name)
		_check(stream.get_length() >= 3.0 and stream.get_length() <= 12.0
			and is_equal_approx(stream.get_length(), float(schichten[name]["dauer"])),
			"%s: Länge wie angegeben (%.1f s)" % [name, stream.get_length()])
		_check(pegel[1] <= int(atmo.SPITZE_MAX * 32000) + 1 and pegel[0] > 1000.0,
			"%s: hörbar und ohne Übersteuern (Spitze %.0f %%)" % [name, pegel[1] / 327.68])
		_check(naht[0] <= naht[1], "%s: die Schleife schließt ohne Sprung (Naht %d ≤ Umfeld %d)" % [name, naht[0], naht[1]])
		# Leise, aber da: der Effektivwert liegt 15 bis 30 dB unter der Musik,
		# und auch Spitzen (Knistern, Tropfen) bleiben unter einem Knopf-Klick.
		_check(laut_db <= _musik_rms_db - 15.0 and laut_db >= _musik_rms_db - 30.0,
			"%s: 15 bis 30 dB unter der Musik (%.1f dB gegen %.1f dB)" % [name, laut_db, _musik_rms_db])
		_check(spitze_db < klick_db, "%s: Spitzen unter dem Knopf-Klick (%.1f dB gegen %.1f dB)"
			% [name, spitze_db, klick_db])
		# Läuft minutenlang: kein Moment springt heraus, nichts klingt grell.
		var ausbruch: float = _db(_lautestes_fenster(stream)) - _db(pegel[0])
		_check(ausbruch <= 10.0, "%s: keine plötzlichen Spitzen (lauteste 50 ms %+.1f dB über dem Mittel)"
			% [name, ausbruch])
		_check(helligkeiten[name] <= 0.25, "%s: keine grellen Höhen (Helligkeit %.3f)" % [name, helligkeiten[name]])
		# Fester Zufall: dieselbe Schleife bei jedem Start.
		if name == &"brunnen":
			_check(hash((atmo.schleife(name) as AudioStreamWAV).data) == hash(stream.data),
				"%s: bei jedem Rendern dieselbe Schleife" % name)
	_check(abdruecke.size() == reihenfolge.size(), "alle Schleifen unterscheiden sich")
	print("  Rendern aller %d Schleifen: %d ms (im Spiel im Hintergrund-Thread)" % [reihenfolge.size(), render_ms])
	# Unterscheidbar auch im Klangbild: Blätterrauschen ist hell, die Gruft dunkel.
	_check(helligkeiten[&"wald"] > helligkeiten[&"ruinen"] * 1.5
		and helligkeiten[&"ruinen"] > helligkeiten[&"gruft"] * 1.3,
		"Wald heller als Ruinen, Ruinen heller als Gruft (%.3f > %.3f > %.3f)"
		% [helligkeiten[&"wald"], helligkeiten[&"ruinen"], helligkeiten[&"gruft"]])


## Größter Effektivwert eines 50-ms-Fensters (Mono), in Abtastwert-Einheiten.
func _lautestes_fenster(stream: AudioStreamWAV) -> float:
	var daten := stream.data
	var fenster := int(0.05 * stream.mix_rate)
	var lautest := 0.0
	var summe := 0.0
	for i in daten.size() / 2:
		var v := daten.decode_s16(i * 2)
		summe += float(v) * v
		if (i + 1) % fenster == 0:
			lautest = maxf(lautest, sqrt(summe / fenster))
			summe = 0.0
	return lautest


func _test_atmo_blenden() -> void:
	print("Atmo: Abstand, Blenden, Kampf:")
	var skript: GDScript = load("res://autoload/atmo.gd")
	# Lautstärke fällt mit dem Abstand.
	var fallend := true
	var vorher := 2.0
	for zehntel in range(0, 90, 5):
		var wert: float = skript.naehe(zehntel / 10.0, 1.3, 7.0)
		if wert > vorher or wert < 0.0 or wert > 1.0:
			fallend = false
		vorher = wert
	_check(fallend and skript.naehe(0.5, 1.3, 7.0) == 1.0 and skript.naehe(7.0, 1.3, 7.0) == 0.0
		and skript.naehe(4.0, 1.3, 7.0) < 0.5 * skript.naehe(1.3, 1.3, 7.0),
		"Stärke fällt mit dem Abstand: voll an der Quelle, stumm ab der Grenze (%.2f in 4 Einheiten)"
		% skript.naehe(4.0, 1.3, 7.0))
	_check(skript.pegel_db(&"lagerfeuer", 1.0) == float(skript.SCHICHTEN[&"lagerfeuer"]["db"])
		and skript.pegel_db(&"lagerfeuer", 0.5) < skript.pegel_db(&"lagerfeuer", 1.0) - 5.9,
		"halbe Stärke = 6 dB leiser")
	# Blenden: nie springen, auch nicht nach einem Laderuckler.
	_check(skript.SCHRITT_MAX / skript.BLENDZEIT <= 0.1 and skript.BLENDZEIT >= 0.3,
		"je Bild höchstens ein Zehntel des Wegs, ganze Blende %.1f s" % skript.BLENDZEIT)

	var atmo: Node = skript.new()
	root.add_child(atmo)
	atmo._abbrechen = true  # der Render-Thread endet nach seiner ersten Schleife
	_check(atmo.process_mode == Node.PROCESS_MODE_ALWAYS, "Blenden laufen auch hinter pausierenden Fenstern")
	var alle_am_bus := true
	for name in atmo._spieler:
		(atmo._spieler[name] as AudioStreamPlayer).stream = _stille_schleife(2.0)
		if (atmo._spieler[name] as AudioStreamPlayer).bus != &"Effekte":
			alle_am_bus = false
	_check(alle_am_bus and atmo._spieler.size() == skript.SCHICHTEN.size(),
		"jede Schicht spielt über den Effekte-Bus (Regler „Effekte“ gilt)")
	var hoehle: AudioStreamPlayer = atmo._spieler[&"hoehle"]
	var dungeon := Node.new()
	root.add_child(dungeon)
	atmo.ort(dungeon, {skript.biom_schicht(Enums.Biome.CAVE): 1.0})
	_check(atmo.soll(&"hoehle") == 1.0 and atmo.ist(&"hoehle") == 0.0 and not hoehle.playing,
		"ein Ort verlangt seine Schicht, sie beginnt stumm")
	atmo._blenden(0.05)
	_check(hoehle.playing and is_equal_approx(atmo.ist(&"hoehle"), 0.1)
		and is_equal_approx(hoehle.volume_db, skript.pegel_db(&"hoehle", 0.1)),
		"sie blendet weich ein (erstes Bild: Stärke %.2f, %.0f dB)" % [atmo.ist(&"hoehle"), hoehle.volume_db])
	for i in 12:
		atmo._blenden(0.05)
	_check(atmo.ist(&"hoehle") == 1.0 and is_equal_approx(hoehle.volume_db, float(skript.SCHICHTEN[&"hoehle"]["db"]))
		and not atmo.is_processing(),
		"nach der Blende steht die volle Lautstärke, danach kostet die Atmo kein Bild mehr")
	var andere_stumm := true
	for name in atmo._spieler:
		if name != &"hoehle" and (atmo._spieler[name] as AudioStreamPlayer).playing:
			andere_stumm = false
	_check(andere_stumm, "alle anderen Schichten schweigen")
	# Kampf (und Menü, Ebenenwechsel): die Dungeon-Szene verlässt den Baum.
	root.remove_child(dungeon)
	_check(atmo.soll(&"hoehle") == 0.0 and atmo.is_processing() and hoehle.playing,
		"verlässt der Ort den Baum (Kampf), blendet die Atmo aus statt abzureißen")
	atmo._blenden(0.05)
	_check(is_equal_approx(atmo.ist(&"hoehle"), 0.9) and hoehle.playing, "erstes Bild der Blende: noch 90 %")
	for i in 12:
		atmo._blenden(0.05)
	_check(atmo.ist(&"hoehle") == 0.0 and not hoehle.playing and not atmo.is_processing(),
		"im Kampf ist die Atmo stumm (Spieler angehalten)")
	dungeon.free()
	# Ebenenwechsel/Rückkehr: der neue Ort übernimmt; der Abschied des alten
	# (falls er erst danach geht) nimmt ihm nichts weg.
	var stadt := Node.new()
	var alter_ort := Node.new()
	root.add_child(alter_ort)
	root.add_child(stadt)
	atmo.ort(alter_ort, {&"wald": 1.0})
	atmo.ort(stadt, {})
	atmo.ort(stadt, {})  # zweimal anmelden ist erlaubt
	_check(atmo.soll(&"wald") == 0.0, "ein neuer Ort blendet die Schichten des alten aus")
	atmo.abstand(&"lagerfeuer", 1.0)
	atmo.abstand(&"brunnen", 5.0)
	root.remove_child(alter_ort)
	_check(atmo.soll(&"lagerfeuer") == 1.0 and atmo.soll(&"brunnen") > 0.0 and atmo.soll(&"brunnen") < 0.3,
		"Stadt: am Lagerfeuer knistert es voll, der ferne Brunnen ist leise (%.2f)" % atmo.soll(&"brunnen"))
	atmo.abstand(&"lagerfeuer", 30.0)
	_check(atmo.soll(&"lagerfeuer") == 0.0, "weit weg vom Feuer ist es stumm")
	# Schritte gehen an Sfx.schritt — hier an einen Zähler statt an den Klang.
	var zaehler_skript := GDScript.new()
	zaehler_skript.source_code = "extends Node
var schritte := 0
var weich := false
" 		+ "func schritt(weicher_boden := false) -> void:
	schritte += 1
	weich = weicher_boden
"
	zaehler_skript.reload()
	var zaehler: Node = zaehler_skript.new()
	atmo._sfx = zaehler
	atmo.ort(stadt, {}, true)
	atmo.schritt_takt(0.9, 1.0)
	_check(zaehler.schritte == 0, "beim Betreten eines Ortes klingt das Aufsetzen der Figur nicht als Schritt")
	atmo._schritte_ab = 0
	atmo.schritt_takt(0.9, 1.0)
	atmo.schritt_takt(1.2, 1.6)
	_check(zaehler.schritte == 1 and zaehler.weich, "danach: ein Schritt je Landung, auf Waldboden der weiche")
	atmo.ort(stadt, {})
	atmo._schritte_ab = 0
	atmo.schritt_takt(1.9, 2.0)
	_check(zaehler.schritte == 2 and not zaehler.weich, "auf Stein und Pflaster der harte")
	atmo.enabled = false
	atmo.schritt_takt(2.9, 3.0)
	_check(zaehler.schritte == 2, "abgeschaltet klingt kein Schritt")
	zaehler.free()
	atmo.abstand(&"lagerfeuer", 1.0)
	for i in 12:
		atmo._blenden(0.05)
	_check(atmo.ist(&"lagerfeuer") == 0.0 and atmo.ist(&"brunnen") == 0.0, "abgeschaltet bleibt die Atmo stumm")
	alter_ort.free()
	root.remove_child(stadt)
	stadt.free()
	root.remove_child(atmo)
	atmo.free()


## Tupfer und Einzelklänge: was sie sind (leise, ohne Knacks, fest gewürfelt,
## in mehreren Fassungen) und wann sie erklingen (nur an hörbaren Schichten, in
## ungleichen Abständen, gestreut), dazu die Böen der Schleifen.
func _test_atmo_ereignisse() -> void:
	print("Atmo: Tupfer, Böen, seltene Einzelklänge:")
	var skript: GDScript = load("res://autoload/atmo.gd")
	var sfx: Node = load("res://autoload/sfx.gd").new()
	var klick_db: float = _db(_pegel(sfx.generate_all()[&"ui_klick"])[1]) + sfx.MASTER_VOLUME_DB
	sfx.free()
	var selten := true
	var kaputt: Array[String] = []
	var abdruecke := {}
	var anzahl := 0
	var render_ms := 0
	for name: StringName in skript.REIHENFOLGE:
		var eintrag: Dictionary = skript.EREIGNISSE.get(name, {})
		var arten: Array = eintrag.get("arten", [])
		var pause: Vector2 = eintrag.get("pause", Vector2.ZERO)
		var takt: Vector2 = (skript.TUPFER.get(name, {}) as Dictionary).get("pause", Vector2.ZERO)
		if arten.size() < 2 or pause.x < 5.0 or pause.y < pause.x * 1.5 \
				or takt.x < 0.2 or takt.y < takt.x * 3.0 or not skript.BOEEN.has(name):
			selten = false
		var klaenge := {}  # Kennung » Stream
		var beginn := Time.get_ticks_msec()
		for variante: int in skript.TUPFER_VARIANTEN:
			klaenge["tupfer %d" % variante] = skript.tupfer(name, variante)
		for art: StringName in arten:
			for variante: int in skript.VARIANTEN:
				klaenge["%s %d" % [art, variante]] = skript.ereignis(name, art, variante)
		render_ms += Time.get_ticks_msec() - beginn
		for kennung: String in klaenge:
			var stream: AudioStreamWAV = klaenge[kennung]
			anzahl += 1
			abdruecke[hash(stream.data)] = true
			var pegel := _pegel(stream)
			var spitze_db: float = _db(pegel[1]) + float(skript.SCHICHTEN[name]["db"])
			var rand := maxi(absi(stream.data.decode_s16(0)), absi(stream.data.decode_s16(stream.data.size() - 2)))
			if stream.stereo or stream.loop_mode != AudioStreamWAV.LOOP_DISABLED \
					or stream.get_length() < 0.3 or stream.get_length() > 6.0 or pegel[0] < 100.0 \
					or pegel[1] > int(skript.SPITZE_MAX * 32000) + 1 or spitze_db >= klick_db or rand > 100:
				kaputt.append("%s/%s: %.2f s, im Spiel %.1f dB, Effektivwert %.0f, Rand %d"
					% [name, kennung, stream.get_length(), spitze_db, pegel[0], rand])
	for zeile in kaputt:
		printerr("    " + zeile)
	_check(selten, "jede Schicht hat Tupfer, Böen, mindestens zwei Einzelklang-Sorten und ungleiche Pausen")
	_check(skript.TUPFER_VARIANTEN >= 4 and skript.VARIANTEN >= 2, "jeder Klang hat mehrere Fassungen")
	_check(kaputt.is_empty(), "%d Tupfer und Einzelklänge: mono, einmalig, kurz, ohne Knacks, leiser als der Knopf-Klick" % anzahl)
	_check(abdruecke.size() == anzahl, "alle Tupfer, Sorten und Fassungen unterscheiden sich (%d)" % abdruecke.size())
	_check(hash((skript.ereignis(&"hoehle", &"steine", 1) as AudioStreamWAV).data)
		== hash((skript.ereignis(&"hoehle", &"steine", 1) as AudioStreamWAV).data)
		and hash((skript.tupfer(&"hoehle", 1) as AudioStreamWAV).data)
		== hash((skript.tupfer(&"hoehle", 1) as AudioStreamWAV).data),
		"bei jedem Rendern dieselben Klänge")
	print("  Rendern aller %d Tupfer und Einzelklänge: %d ms (im Spiel im Hintergrund-Thread)" % [anzahl, render_ms])
	# Die Schwankung in den Schleifen: schließt über die Naht, wiederholt sich
	# aber nicht in sich (keine Sinuswelle).
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var welle: PackedFloat32Array = skript._zufall(rng, 8000, 0.1, 1000)
	var abweichung := 0.0
	for i in 4000:
		abweichung += absf(welle[i] - welle[i + 4000])
	_check(absf(welle[0] - welle[7999]) < 0.02 and abweichung / 4000.0 > 0.1,
		"Schwankungen sind unregelmäßig und schließen die Schleife (Hälften weichen um %.2f ab)" % (abweichung / 4000.0))

	var atmo: Node = skript.new()
	root.add_child(atmo)
	atmo._abbrechen = true  # der Render-Thread endet nach seiner ersten Schleife
	var alle_am_bus := true
	for name in atmo._spieler:
		(atmo._spieler[name] as AudioStreamPlayer).stream = _stille_schleife(2.0)
		for sorte in (atmo._rufe[name] as Array).size():
			atmo._ruf_fertig(name, sorte, _stille_schleife(1.0))
			atmo._ruf_fertig(name, sorte, _stille_schleife(1.0))
		atmo._tupfer_fertig(name, _stille_schleife(1.0))
		for player: AudioStreamPlayer in [atmo._rufer[name]] + atmo._stimmen[name]:
			if player.bus != &"Effekte":
				alle_am_bus = false
	_check(alle_am_bus and atmo._uhr.is_stopped(),
		"Tupfer und Einzelklänge laufen über den Effekte-Bus; ohne Ort tickt keine Uhr")
	var schleife: AudioStreamPlayer = atmo._spieler[&"hoehle"]
	var rufer: AudioStreamPlayer = atmo._rufer[&"hoehle"]
	var stimmen: Array = atmo._stimmen[&"hoehle"]
	var hoehle := Node.new()
	root.add_child(hoehle)
	atmo.ort(hoehle, {&"hoehle": 1.0})
	for i in 12:
		atmo._blenden(0.05)
	var pause: Vector2 = skript.EREIGNISSE[&"hoehle"]["pause"]
	var takt: Vector2 = skript.TUPFER[&"hoehle"]["pause"]
	atmo._ticken(pause.x * 0.5 - 0.1)
	_check(not atmo._uhr.is_stopped() and not rufer.playing, "beim Betreten ruft nichts sofort")
	atmo._ticken(pause.y)
	var abschlag := float(rufer.get_meta(&"dazu", 1.0))
	_check(rufer.playing and abschlag <= 0.0 and abschlag >= -5.0
		and is_equal_approx(rufer.volume_db, skript.pegel_db(&"hoehle", 1.0) + abschlag)
		and rufer.pitch_scale >= 0.9 and rufer.pitch_scale <= 1.1
		and float(atmo._warten[&"hoehle"]) >= pause.x,
		"nach der Wartezeit erklingt ein Einzelklang, gestreut; danach folgt eine neue Pause (%.1f s)"
		% float(atmo._warten[&"hoehle"]))
	var andere_stumm := true
	for name in atmo._rufer:
		if name != &"hoehle":
			for player: AudioStreamPlayer in [atmo._rufer[name]] + atmo._stimmen[name]:
				if player.playing:
					andere_stumm = false
	_check(andere_stumm, "nur die hörbare Schicht ruft und tupft")
	var erste_sorte := int(atmo._zuletzt[&"hoehle"])
	var nie_gleich := true
	for i in 8:
		atmo._ticken(pause.y)
		if int(atmo._zuletzt[&"hoehle"]) == erste_sorte:
			nie_gleich = false
		erste_sorte = int(atmo._zuletzt[&"hoehle"])
	_check(nie_gleich, "nie zweimal dieselbe Sorte hintereinander")
	for i in 20:
		atmo._ticken(takt.y)
	var belegt := 0
	var tonhoehen := {}
	for stimme: AudioStreamPlayer in stimmen:
		if stimme.playing:
			belegt += 1
		tonhoehen[stimme.pitch_scale] = true
	_check(belegt == skript.STIMMEN and tonhoehen.size() > 1,
		"Tupfer überlagern sich (höchstens %d) in wechselnder Höhe" % skript.STIMMEN)
	var db: float = skript.SCHICHTEN[&"hoehle"]["db"]
	var weite: float = skript.BOEEN[&"hoehle"]
	var tiefste := 100.0
	var hoechste := -100.0
	var in_grenzen := true
	for i in 1200:  # eine Minute
		atmo._ticken(skript.TAKT)
		tiefste = minf(tiefste, schleife.volume_db)
		hoechste = maxf(hoechste, schleife.volume_db)
		if schleife.volume_db < db - weite - 0.01 or schleife.volume_db > db + weite * 0.4 + 0.01 \
				or absf(schleife.pitch_scale - 1.0) > weite * 0.004 + 0.001:
			in_grenzen = false
	_check(in_grenzen and hoechste - tiefste > weite * 0.4,
		"Böen: die Schleife schwankt in Grenzen (%.1f bis %.1f dB)" % [tiefste, hoechste])
	atmo.ort(hoehle, {})
	atmo._blenden(0.05)
	var leiser: float = skript.pegel_db(&"hoehle", 0.9)
	_check(rufer.playing and is_equal_approx(rufer.volume_db, leiser + float(rufer.get_meta(&"dazu")))
		and is_equal_approx(stimmen[0].volume_db, leiser + float(stimmen[0].get_meta(&"dazu"))),
		"laufende Tupfer und Einzelklänge blenden mit ihrer Schicht aus")
	for i in 12:
		atmo._blenden(0.05)
	atmo._ticken(skript.TAKT)
	var alles_still := not rufer.playing and not schleife.playing
	for stimme: AudioStreamPlayer in stimmen:
		alles_still = alles_still and not stimme.playing
	_check(alles_still and atmo._uhr.is_stopped(), "stumme Atmo: nichts klingt, die Uhr steht")
	root.remove_child(hoehle)
	hoehle.free()
	root.remove_child(atmo)
	atmo.free()


func _test_schritte_und_orte() -> void:
	print("Schritte und Orte:")
	var skript: GDScript = load("res://autoload/atmo.gd")
	_check(not skript.schritt_faellig(3.0, 3.0) and not skript.schritt_faellig(3.2, 3.6)
		and skript.schritt_faellig(3.9, 4.02) and skript.schritt_faellig(3.7, 4.0),
		"ein Schritt klingt genau, wenn der Hopser landet (auch beim Anhalten)")
	# Eine Sekunde laufen, dann stehen: der Takt der Lauf-Animation.
	var welt_bau: GDScript = load("res://scripts/dungeon/welt_bau.gd")
	var phase := 0.0
	var schritte := 0
	for bild in 120:
		var neu: float = welt_bau.naechster_hopser(phase, bild < 60, 1.0 / 60.0)
		if skript.schritt_faellig(phase, neu):
			schritte += 1
		phase = neu
	_check(schritte == ceili(welt_bau.HOPSER_TEMPO), "eine Sekunde Laufen = %d Schritte, im Stand keiner mehr" % schritte)

	var sfx: Node = load("res://autoload/sfx.gd").new()
	var sounds: Dictionary = sfx.generate_all()
	var klick_db := _db(_pegel(sounds[&"ui_klick"])[1])
	print("  Knopf-Klick: Spitze %.1f dB in der Datei" % klick_db)
	for name: StringName in [&"schritt", &"schritt_weich"]:
		if not sounds.has(name):
			_check(false, "Klang %s existiert" % name)
			continue
		var stream: AudioStreamWAV = sounds[name]
		var spitze_db: float = _db(_pegel(stream)[1]) + sfx.SCHRITT_DB
		_check(stream.get_length() < 0.1 and name in sfx.VARIIERT,
			"%s: kurz (%.3f s) und mit Tonhöhenvariation" % [name, stream.get_length()])
		_check(spitze_db <= klick_db - 10.0,
			"%s: mindestens 10 dB leiser als der Knopf-Klick (%.1f dB gegen %.1f dB)" % [name, spitze_db, klick_db])
	if sounds.has(&"schritt") and sounds.has(&"schritt_weich"):
		_check(_helligkeit(sounds[&"schritt_weich"]) < _helligkeit(sounds[&"schritt"]),
			"Waldboden klingt dumpfer als Stein")
	for name: StringName in [&"tuer", &"rastlager", &"menue"]:
		_check(sounds.has(name) and (sounds[name] as AudioStreamWAV).get_length() < 1.2,
			"Klang %s existiert und ist kurz" % name)
	sfx.free()

	# Verdrahtung in den Szenen (Quelltext): Wer die Atmo verlangt, wer den Takt gibt.
	var dungeon := FileAccess.get_file_as_string("res://scripts/dungeon/dungeon_scene.gd")
	var stadt := FileAccess.get_file_as_string("res://scripts/ui/stadt_scene.gd")
	_check(dungeon.contains("Atmo.ort(self, {Atmo.biom_schicht(card.biome): 1.0}"),
		"der Dungeon verlangt die Atmo seines Bioms")
	_check(stadt.contains("Atmo.ort(self, {})") and stadt.contains("Atmo.abstand(&\"lagerfeuer\"")
		and stadt.contains("Atmo.abstand(&\"brunnen\""),
		"die Stadt mischt Lagerfeuer und Brunnen nach Abstand")
	_check(FileAccess.get_file_as_string("res://scripts/dungeon/dungeon_welt_3d.gd").contains("Atmo.schritt_takt(")
		and FileAccess.get_file_as_string("res://scripts/stil3d/stadt_kulisse.gd").contains("Atmo.schritt_takt("),
		"Dungeon und Stadt geben den Schritt-Takt aus der Lauf-Animation")
	var kampf_frei := true
	for datei in ["res://scripts/ui/battle_scene.gd", "res://scripts/ui/coop_battle_scene.gd",
			"res://scripts/stil3d/kampf_buehne_3d.gd"]:
		if FileAccess.get_file_as_string(datei).contains("Atmo."):
			kampf_frei = false
	_check(kampf_frei, "der Kampf verlangt keine Atmo (dort schweigt sie)")
	# Öffnen-Klänge der Stadt und des Rastlagers.
	_check(_abschnitt(stadt, "func wahl_zeigen", "\nfunc ").contains("Sfx.play(&\"menue\")"),
		"Portal-, Lagerfeuer-Auswahl und Stadt-Menü öffnen mit Klang")
	var wechsel := _abschnitt(stadt, "func _wechseln", "\nfunc ")
	_check(wechsel.contains("Sfx.play(&\"tuer\")") and wechsel.contains("Sfx.play(&\"treppe\")")
		and wechsel.contains("Sfx.play(&\"menue\")"),
		"Gebäude betreten, Portal und Kartenlager klingen")
	_check(_abschnitt(dungeon, "func _show_completion", "\nfunc ").contains("Sfx.play(&\"rastlager\")"),
		"das Rastlager-Fenster öffnet mit Klang")
