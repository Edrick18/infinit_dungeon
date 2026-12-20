extends SceneTree
## Erzeugt Effekte, Umgebungsschleifen und Musik, misst Erzeugungszeit und Pegel
## und speichert alles als WAV (zum Anhören und Vergleichen):
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/klang_export.gd -- --ziel=C:/pfad [--nur=effekte,umgebung,musik]
## Ausgabe je Klang: Länge, Spitze und lautestes 50-ms-Fenster in dBFS.


func _init() -> void:
	var ziel := ""
	var nur: PackedStringArray = ["effekte", "umgebung", "musik"]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ziel="):
			ziel = arg.trim_prefix("--ziel=")
		elif arg.begins_with("--nur="):
			nur = arg.trim_prefix("--nur=").split(",", false)
	if "effekte" in nur:
		var sfx: Node = load("res://autoload/sfx.gd").new()
		var t := Time.get_ticks_msec()
		var klaenge: Dictionary = sfx.generate_all()
		print("== effekte: %d Klänge in %d ms" % [klaenge.size(), Time.get_ticks_msec() - t])
		for name in klaenge:
			_ablegen(ziel, "effekte", String(name), klaenge[name])
		sfx.free()
	if "umgebung" in nur:
		var atmo: GDScript = load("res://autoload/atmo.gd")
		for name in atmo.REIHENFOLGE:
			var t := Time.get_ticks_msec()
			var stream: AudioStreamWAV = atmo.schleife(name)
			print("== umgebung %s in %d ms" % [name, Time.get_ticks_msec() - t])
			_ablegen(ziel, "umgebung", String(name), stream)
	if "musik" in nur:
		var musik: Node = load("res://autoload/music.gd").new()
		for name in musik.RENDER_REIHENFOLGE:
			var t := Time.get_ticks_msec()
			var stream: AudioStreamWAV
			if name == &"sieg":
				stream = musik.render_sieg()
			elif name == &"niederlage":
				stream = musik.render_niederlage()
			else:
				stream = musik.render_partitur(musik.PARTITUREN[name])
			print("== musik %s in %d ms" % [name, Time.get_ticks_msec() - t])
			_ablegen(ziel, "musik", String(name), stream)
		musik.free()
	quit(0)


func _ablegen(ziel: String, gruppe: String, name: String, stream: AudioStreamWAV) -> void:
	var daten := stream.data
	var kanaele := 2 if stream.stereo else 1
	var fenster := int(stream.mix_rate * 0.05) * kanaele
	var anzahl := daten.size() / 2
	var spitze := 0.0
	var lautest := 0.0
	var summe := 0.0
	for i in anzahl:
		var w := daten.decode_s16(i * 2) / 32768.0
		spitze = maxf(spitze, absf(w))
		summe += w * w
		if (i + 1) % fenster == 0 or i == anzahl - 1:
			lautest = maxf(lautest, sqrt(summe / fenster))
			summe = 0.0
	print("MASS %s %s laenge=%.2f spitze=%.1f laut=%.1f hz=%d stereo=%d" % [gruppe, name,
		stream.get_length(), linear_to_db(maxf(spitze, 0.00001)), linear_to_db(maxf(lautest, 0.00001)),
		stream.mix_rate, int(stream.stereo)])
	if ziel != "":
		var ordner := ziel.path_join(gruppe)
		DirAccess.make_dir_recursive_absolute(ordner)
		stream.save_to_wav(ordner.path_join(name + ".wav"))
